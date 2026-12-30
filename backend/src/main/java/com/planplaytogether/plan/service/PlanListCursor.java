package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.plan.domain.PlanListSort;
import com.planplaytogether.plan.domain.PlanStatusFilter;
import com.planplaytogether.plan.repository.PlanListKey;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.Base64;
import java.util.Objects;
import java.util.UUID;

/**
 * The opaque cursor of a date-ordered plan list. It carries the request's {@code sort}, {@code status} and
 * {@code today}, so a next page is only ever read in the order that produced it: a cursor from another order (or
 * from the default, joined-order list) is {@code 400 VALIDATION_FAILED} on field {@code cursor}.
 */
public record PlanListCursor(PlanListSort sort, PlanStatusFilter status, LocalDate today, PlanListKey key) {

    private static final String VERSION = "d1";

    public PlanListCursor {
        Objects.requireNonNull(sort, "sort");
        Objects.requireNonNull(status, "status");
        Objects.requireNonNull(today, "today");
        Objects.requireNonNull(key, "key");
    }

    public String encode() {
        String raw = String.join(":", VERSION, sort.name(), status.name(), today.toString(),
                Integer.toString(key.group()), Long.toString(key.key1()), Long.toString(key.key2()),
                key.id().toString());
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.getBytes(StandardCharsets.UTF_8));
    }

    /** The position to continue after, if {@code cursor} was produced by this exact order. */
    public static PlanListKey decode(String cursor, PlanListSort sort, PlanStatusFilter status, LocalDate today) {
        PlanListCursor decoded;
        try {
            String[] parts = new String(Base64.getUrlDecoder().decode(cursor), StandardCharsets.UTF_8).split(":");
            if (parts.length != 8 || !VERSION.equals(parts[0]) || parts[7].length() != 36) {
                throw new IllegalArgumentException("malformed cursor");
            }
            decoded = new PlanListCursor(PlanListSort.valueOf(parts[1]), PlanStatusFilter.valueOf(parts[2]),
                    LocalDate.parse(parts[3]), new PlanListKey(Integer.parseInt(parts[4]), Long.parseLong(parts[5]),
                            Long.parseLong(parts[6]), UUID.fromString(parts[7])));
        } catch (RuntimeException ex) {
            throw DomainException.invalidField("cursor", "is not a valid cursor");
        }
        if (decoded.sort() != sort || decoded.status() != status || !decoded.today().equals(today)) {
            throw DomainException.invalidField("cursor", "belongs to a different sort, status or today");
        }
        return decoded.key();
    }
}
