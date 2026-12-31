# M8.4 — Reprise déterministe de la publication

## Besoin

Un runner annulé ou des checks absents/en attente ne doivent ni provoquer un
merge ni déclencher une session LLM de correction. La factory doit réessayer
dans une limite configurable puis se suspendre sans perdre le travail validé.

## Critères d'acceptation

- R1 : un résultat CI explicitement rouge reste distinct d'une absence de verdict.
- R2 : une absence de verdict déclenche au plus CI_RETRIES nouvelles vérifications
  après CI_RETRY_WAIT secondes. À épuisement, sortie 6, clone intact, sans parking
  métier ; un nouveau run reprend automatiquement. STOP reste respecté.
- R3 : un workflow terminé dont les jobs sont tous concluants ou annulés et dont
  au moins un job est annulé peut être relancé via l'API GitHub des jobs échoués.
  Aucun workflow avec un vrai échec ou un résultat incomplet n'est relancé par
  ce mécanisme. L'option CI_RERUN_CANCELLED=0 le désactive.
- R4 : un refus de l'API de relance n'est pas un échec du code ; aucun LLM n'est
  appelé pour corriger l'infrastructure. Le nombre de relances est borné par
  les tentatives de vérification, au plus une par workflow et vérification.
- R5 : après validation d'une combinaison, conserver une preuve de préparation
  extérieure au clone, liée au SHA de la tranche et au SHA du tronc. À reprise
  sur ces deux SHA avec clone propre, la publication reprend sans nouvelle
  review. Si l'un change, refaire les contrôles normaux.
- R6 : aucune fusion sans verdict vert ; le SHA attendu et le tronc sont
  vérifiés à nouveau. Une panne réseau reste soumise au budget de retries
  existant ; aucun contournement des portes humaines ou du contrôle de portée.

Le superviseur externe peut relancer après le code 6 ; aucun service persistant
ni polling sans borne n'est introduit. Les checks GitHub réels restent l'autorité.
