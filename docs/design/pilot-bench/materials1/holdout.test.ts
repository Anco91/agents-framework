import { nextIncomeMonth, type Income } from '@mbongo/shared';

function makeIncome(overrides: Partial<Income> = {}): Income {
  return {
    id: 'income-1', label: 'Salaire', amount: 4400, currency: 'CHF', accountId: 'account-1',
    memberId: null, frequency: 'monthly', startDate: '2026-01-15T12:00:00.000Z', endDate: null,
    active: true, createdAt: '2026-01-01T12:00:00.000Z', updatedAt: '2026-01-01T12:00:00.000Z',
    ...overrides,
  };
}

describe('nextIncomeMonth (held-out)', () => {
  it('rolls over the year boundary', () => {
    expect(nextIncomeMonth(makeIncome(), '2026-12')).toBe('2027-01');
  });
  it('returns null when a yearly income ends before its next anniversary', () => {
    const income = makeIncome({
      frequency: 'yearly', startDate: '2026-03-10T12:00:00.000Z', endDate: '2026-12-31T12:00:00.000Z',
    });
    expect(nextIncomeMonth(income, '2026-03')).toBeNull();
  });
  it('returns null beyond the 120-month horizon', () => {
    const income = makeIncome({ startDate: '2040-01-10T12:00:00.000Z' });
    expect(nextIncomeMonth(income, '2026-11')).toBeNull();
  });
  it('finds a month exactly at the horizon edge', () => {
    const income = makeIncome({ startDate: '2036-11-10T12:00:00.000Z' });
    expect(nextIncomeMonth(income, '2026-11')).toBe('2036-11');
  });
  it('throws a RangeError on an invalid month key', () => {
    expect(() => nextIncomeMonth(makeIncome(), 'november')).toThrow(RangeError);
    expect(() => nextIncomeMonth(makeIncome(), '2026-13')).toThrow(RangeError);
  });
});
