package com.planplaytogether.chat.domain;

import com.planplaytogether.common.error.DomainException;
import java.util.Locale;

/** A plan section with its own "seen" marker; chat has its read marker instead. */
public enum PlanSection {
    ITINERARY, EXPENSES;

    /** {@code itinerary} / {@code expenses} from the URL; anything else → {@code 400 VALIDATION_FAILED} on section. */
    public static PlanSection fromPath(String value) {
        for (PlanSection section : values()) {
            if (section.name().toLowerCase(Locale.ROOT).equals(value)) {
                return section;
            }
        }
        throw DomainException.invalidField("section", "must be itinerary or expenses");
    }
}
