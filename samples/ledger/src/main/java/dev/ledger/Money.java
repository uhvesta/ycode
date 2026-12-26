package dev.ledger;

public record Money(long cents) {
    public static final Money ZERO = new Money(0);

    public Money plus(Money other) {
        return new Money(Math.addExact(cents, other.cents));
    }

    public Money negated() {
        return new Money(Math.negateExact(cents));
    }
}
