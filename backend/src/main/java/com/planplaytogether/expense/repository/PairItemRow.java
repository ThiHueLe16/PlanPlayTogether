package com.planplaytogether.expense.repository;

import java.time.Instant;
import java.util.UUID;

/**
 * One line of the audit trail between two people: an expense share or a confirmed settlement, with its signed effect
 * from "my" side (+ they owe me more / I paid them; − the other way).
 */
public record PairItemRow(String type, UUID id, String title, Instant at, long effectMinor) {
}
