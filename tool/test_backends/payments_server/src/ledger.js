// Double-entry ledger. Amounts are integers in the currency's smallest unit
// used by the platform (whole dinars for IQD). Every entry sums to zero.

export class Ledger {
  entries = [];

  /** lines: [account, signedAmount][] - positive is debit, negative credit. */
  post(ref, currency, lines) {
    const kept = lines.filter(([, amount]) => amount !== 0);
    if (!kept.every(([, amount]) => Number.isSafeInteger(amount))) throw new Error('ledger: not an integer');
    if (kept.reduce((sum, [, amount]) => sum + amount, 0) !== 0) throw new Error(`ledger: ${ref} does not balance`);
    if (kept.length) this.entries.push({ ref, currency, lines: kept });
  }

  /** Debits minus credits. */
  balance(account, currency) {
    let total = 0;
    for (const entry of this.entries) {
      if (entry.currency !== currency) continue;
      for (const [name, amount] of entry.lines) if (name === account) total += amount;
    }
    return total;
  }

  /** What the platform holds for a merchant (platform settlement). */
  owedToMerchant(id, currency) {
    return -this.balance(`payable:${id}`, currency) || 0;
  }

  /** Commission a merchant owes the platform (direct settlement). */
  owedByMerchant(id, currency) {
    return this.balance(`receivable:${id}`, currency);
  }
}
