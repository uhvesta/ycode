package dev.ledger;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.stream.Collectors;

/**
 * A double-entry ledger. Every transaction must balance, and posted
 * transactions never change.
 */
public final class Ledger {
    private static final int MAX_LEGS = 64;

    private final Clock clock;
    private final Map<String, Money> balances = new ConcurrentHashMap<>();
    private final List<Transaction> journal = new ArrayList<>();

    public sealed interface Outcome permits Posted, Rejected {}

    public record Posted(long sequence, Instant at) implements Outcome {}

    public record Rejected(Reason reason) implements Outcome {}

    public record Leg(String account, Money amount) {}

    public record Transaction(String memo, List<Leg> legs) {}

    public enum Reason {
        EMPTY,
        TOO_MANY_LEGS,
        UNBALANCED
    }

    public Ledger(Clock clock) {
        this.clock = clock;
    }

    /** Posts a transaction, or says why it can't be posted. */
    public synchronized Outcome post(Transaction tx) {
        var problem = check(tx);
        if (problem != null) {
            return new Rejected(problem);
        }
        for (Leg leg : tx.legs()) {
            balances.merge(leg.account(), leg.amount(), Money::plus);
        }
        journal.add(tx);
        return new Posted(journal.size(), clock.instant());
    }

    private static Reason check(Transaction tx) {
        if (tx.legs().isEmpty()) {
            return Reason.EMPTY;
        }
        if (tx.legs().size() > MAX_LEGS) {
            return Reason.TOO_MANY_LEGS;
        }
        long total = tx.legs().stream().mapToLong(l -> l.amount().cents()).sum();
        return total == 0 ? null : Reason.UNBALANCED;
    }

    public Money balance(String account) {
        return balances.getOrDefault(account, Money.ZERO);
    }

    @Override
    public String toString() {
        return balances.entrySet().stream()
                .sorted(Map.Entry.comparingByKey())
                .map(e -> "%-24s %10d".formatted(e.getKey(), e.getValue().cents()))
                .collect(Collectors.joining("\n"));
    }
}
