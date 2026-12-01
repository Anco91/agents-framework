import { nextIncomeMonth, type Income } from '@mbongo/shared';

function makeIncome(overrides: Partial<Income> = {}): Income {
  return {
    id: 'income-1',
    label: 'Salaire',
    amount: 4400,
    currency: 'CHF',
    accountId: 'account-1',
    memberId: null,
    frequency: 'monthly',
    startDate: '2026-01-15T12:00:00.000Z',
    endDate: null,
    active: true,
    createdAt: '2026-01-01T12:00:00.000Z',
    updatedAt: '2026-01-01T12:00:00.000Z',
    ...overrides,
  };
}

describe('nextIncomeMonth', () => {
  it('returns the following month for a monthly income', () => {
    expect(nextIncomeMonth(makeIncome(), '2026-11')).toBe('2026-12');
  });

  it('jumps to the start month when the income has not started yet', () => {
    const income = makeIncome({ startDate: '2027-03-10T12:00:00.000Z' });
    expect(nextIncomeMonth(income, '2026-11')).toBe('2027-03');
  });

  it('returns the next anniversary month for a yearly income', () => {
    const income = makeIncome({ frequency: 'yearly', startDate: '2026-03-10T12:00:00.000Z' });
    expect(nextIncomeMonth(income, '2026-02')).toBe('2026-03');
    expect(nextIncomeMonth(income, '2026-03')).toBe('2027-03');
  });

  it('returns null for an inactive income', () => {
    expect(nextIncomeMonth(makeIncome({ active: false }), '2026-11')).toBeNull();
  });

  it('returns null once the income has ended', () => {
    const income = makeIncome({ endDate: '2026-12-31T12:00:00.000Z' });
    expect(nextIncomeMonth(income, '2026-12')).toBeNull();
  });

  it('returns the current month when it is already due', () => {
    expect(nextIncomeMonth(makeIncome(), '2026-11')).toBe('2026-11');
  });
});
