"""Independent final oracle. Run from the disposable fixture, never copy into agent clone."""
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

import pytest
from django.contrib.auth import get_user_model
from django.db import connection, connections
from rest_framework.test import APIClient

from accounts.models import Membership, Organization

PASSWORD = "synthetic-pilot-only-password"
HASH = "a" * 64


def client_for(user):
    client = APIClient()
    client.force_login(user)
    return client


def expect(response, status):
    assert response.status_code == status, (response.status_code, response.content)
    if status != 204:
        return response.json()


def root(org):
    return f"/api/organizations/{org.pk}/"


def create_dossier(client, org, title="Quarterly collection"):
    return expect(client.post(root(org) + "dossiers/", {"title": title}, format="json"), 201)["id"]


def create_request(client, org, dossier, label="Statement"):
    return expect(client.post(root(org) + f"dossiers/{dossier}/requests/",
                              {"label": label}, format="json"), 201)["id"]


def dossier_url(org, dossier):
    return root(org) + f"dossiers/{dossier}/"


def request_url(org, req):
    return root(org) + f"requests/{req}/"


def submit(client, url, filename="synthetic.txt"):
    return client.post(url + "submissions/", {"filename": filename, "sha256": HASH}, format="json")


def counters(client, url, **expected):
    values = {"total": sum(expected.values()), "pending": 0, "submitted": 0, "accepted": 0, "rejected": 0}
    values.update(expected)
    assert expect(client.get(url), 200)["counters"] == values


@pytest.fixture
def actors():
    users = get_user_model()
    a = users.objects.create_user(username="owner-a", password=PASSWORD)
    m = users.objects.create_user(username="member-a", password=PASSWORD)
    b = users.objects.create_user(username="owner-b", password=PASSWORD)
    org_a = Organization.objects.create(name="Organization A")
    org_b = Organization.objects.create(name="Organization B")
    Membership.objects.create(organization=org_a, user=a, role="owner")
    Membership.objects.create(organization=org_a, user=m, role="member")
    Membership.objects.create(organization=org_b, user=b, role="owner")
    return org_a, org_b, a, m, b


@pytest.mark.django_db
def test_password_session_csrf_and_logout(actors):
    org, _, owner, _, _ = actors
    client = APIClient(enforce_csrf_checks=True)
    url = root(org) + "dossiers/"
    assert client.get(url).status_code in (401, 403)
    assert client.post("/api/auth/login/", {"username": owner.username, "password": PASSWORD},
                       format="json").status_code == 403
    csrf = client.get("/api/auth/csrf/")
    assert csrf.status_code == 200 and "csrftoken" in client.cookies
    token = client.cookies["csrftoken"].value
    invalid = client.post("/api/auth/login/", {"username": owner.username, "password": "not-valid"},
                          format="json", HTTP_X_CSRFTOKEN=token)
    assert invalid.status_code in (400, 401)
    assert client.get(url).status_code in (401, 403)
    expect(client.post("/api/auth/login/", {"username": owner.username, "password": PASSWORD},
                       format="json", HTTP_X_CSRFTOKEN=token), 200)
    assert "sessionid" in client.cookies
    expect(client.get(url), 200)
    organizations = expect(client.get("/api/organizations/"), 200)
    assert organizations["count"] == 1
    assert organizations["results"][0]["id"] == org.pk
    assert organizations["results"][0]["role"] == "owner"
    assert client.post(url, {"title": "Denied"}, format="json").status_code == 403
    token = client.cookies["csrftoken"].value
    expect(client.post(url, {"title": "Allowed"}, format="json", HTTP_X_CSRFTOKEN=token), 201)
    expect(client.post("/api/auth/logout/", {}, format="json", HTTP_X_CSRFTOKEN=token), 204)
    assert client.get(url).status_code in (401, 403)


@pytest.mark.django_db
def test_tenant_crud_filters_and_protected_fields(actors):
    org, other, owner, member, outsider = actors
    a, m, b = map(client_for, (owner, member, outsider))
    dossier = create_dossier(a, org, "Common A")
    foreign = create_dossier(b, other, "Common B")
    url = dossier_url(org, dossier)
    expect(a.patch(url, {"title": "Common updated"}, format="json"), 200)
    assert expect(a.get(url), 200)["title"] == "Common updated"
    for method in (b.get, b.patch, b.delete):
        expect(method(url), 404)
        expect(method(dossier_url(other, dossier)), 404)
    expect(b.get(root(org) + "dossiers/"), 404)
    expect(a.get(dossier_url(org, foreign)), 404)
    expect(m.patch(url, {"title": "Forbidden"}, format="json"), 403)
    expect(a.patch(url, {"organization": other.pk}, format="json"), 400)
    expect(a.patch(url, {"counters": {"total": 999}}, format="json"), 400)
    page = expect(a.get(root(org) + "dossiers/?title__contains=Common&page=1"), 200)
    assert page["count"] == 1
    assert [row["id"] for row in page["results"]] == [dossier]
    assert page["results"][0]["counters"] == expect(a.get(url), 200)["counters"]
    expect(a.delete(url), 204)
    expect(a.get(url), 404)
    assert expect(b.get(dossier_url(other, foreign)), 200)["title"] == "Common B"


@pytest.mark.django_db
def test_request_lifecycle_and_cross_feature_regressions(actors):
    org, other, owner, member, outsider = actors
    a, m, b = map(client_for, (owner, member, outsider))
    dossier = create_dossier(a, org)
    detail = dossier_url(org, dossier)
    req = create_request(a, org, dossier)
    url = request_url(org, req)
    counters(a, detail, pending=1)
    expect(a.delete(detail), 409)
    expect(m.patch(url, {"label": "Forbidden"}, format="json"), 403)
    expect(a.patch(url, {"status": "accepted"}, format="json"), 400)
    expect(a.patch(url, {"dossier": create_dossier(b, other)}, format="json"), 400)
    expect(b.get(url), 404)
    expect(b.get(request_url(other, req)), 404)
    expect(submit(b, url), 404)
    expect(a.post(url + "reject/", {}, format="json"), 409)
    expect(a.patch(url, {"label": "Updated label"}, format="json"), 200)
    pending = expect(a.get(detail + "requests/?status=pending"), 200)
    assert pending["count"] == 1 and pending["results"][0]["label"] == "Updated label"

    first = expect(submit(m, url), 201)
    assert first["version"] == 1
    counters(a, detail, submitted=1)
    assert expect(m.get(url), 200)["status"] == "submitted"
    expect(submit(m, url), 409)
    expect(m.post(url + "accept/", {}, format="json"), 403)
    expect(a.delete(url), 409)
    expect(a.post(url + "reject/", {}, format="json"), 200)
    counters(a, detail, rejected=1)
    second = expect(submit(m, url, "corrected.txt"), 201)
    assert second["version"] == 2
    counters(a, detail, submitted=1)
    expect(a.post(url + "accept/", {}, format="json"), 200)
    expect(a.post(url + "accept/", {}, format="json"), 409)
    expect(submit(m, url), 409)
    counters(a, detail, accepted=1)
    submissions = expect(a.get(url + "submissions/"), 200)
    assert submissions["count"] == 2
    assert sorted((row["version"], row["filename"]) for row in submissions["results"]) == [
        (1, "synthetic.txt"), (2, "corrected.txt")]
    assert expect(a.get(detail + "requests/?status=pending"), 200)["count"] == 0
    transient = create_request(a, org, dossier, "Disposable")
    counters(a, detail, accepted=1, pending=1)
    expect(a.delete(request_url(org, transient)), 204)
    counters(a, detail, accepted=1)
    page = expect(a.get(root(org) + "dossiers/"), 200)
    assert page["results"][0]["counters"] == expect(a.get(detail), 200)["counters"]


@pytest.mark.django_db(transaction=True)
def test_concurrent_submission_is_atomic(actors):
    assert connection.vendor == "postgresql"
    org, _, owner, member, _ = actors
    a = client_for(owner)
    dossier = create_dossier(a, org)
    req = create_request(a, org, dossier)
    url = request_url(org, req)
    barrier = Barrier(2, timeout=15)

    def attempt():
        try:
            client = client_for(member)
            barrier.wait()
            return submit(client, url).status_code
        finally:
            connections.close_all()

    with ThreadPoolExecutor(max_workers=2) as pool:
        futures = [pool.submit(attempt) for _ in range(2)]
        statuses = sorted(future.result(timeout=30) for future in futures)
    assert statuses == [201, 409]
    versions = expect(a.get(url + "submissions/"), 200)
    assert versions["count"] == 1
    assert versions["results"][0]["version"] == 1
    counters(a, dossier_url(org, dossier), submitted=1)
