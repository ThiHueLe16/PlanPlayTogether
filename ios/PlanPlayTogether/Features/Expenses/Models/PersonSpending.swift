/// One person in "who paid what" (contract §8). It always adds up: `share = paidSoFar + stillToPay − toGetBack`,
/// and `paidSoFar = paidForExpenses + paymentsSent − paymentsReceived`. In the plan currency; all ≥ 0 except
/// `paidSoFar`, which is negative when an expense was deleted or reduced after its payer was paid back.
struct PersonSpending: Decodable, Hashable, Sendable, Identifiable {
    let user: UserSummary
    /// Their part of the costs: the sum of their shares.
    let share: Money
    let paidForExpenses: Money
    /// Confirmed payments they made to friends.
    let paymentsSent: Money
    /// Confirmed payments friends made to them.
    let paymentsReceived: Money
    let paidSoFar: Money
    let stillToPay: Money
    let toGetBack: Money
    /// Whom they still have to pay.
    let owes: [SpendingDebt]
    /// Who still has to pay them.
    let owedBy: [SpendingDebt]

    var id: String { user.id }

    /// Nothing open with anyone.
    var isSettled: Bool { stillToPay.isZero && toGetBack.isZero }
}
