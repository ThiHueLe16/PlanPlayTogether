package com.planplaytogether.common.error;

import java.util.Set;
import org.hibernate.exception.ConstraintViolationException;
import org.postgresql.util.PSQLException;
import org.springframework.dao.DataIntegrityViolationException;

/**
 * Tells which named database constraint a {@link DataIntegrityViolationException} came from, so services can map
 * schema-enforced rules (unique handle, plan currency lock …) to contract error codes (CLAUDE.md rule 7).
 * Uses Hibernate's extracted name, else PgJDBC's structured field — never the (localized) message text.
 */
public final class ConstraintViolations {

    private ConstraintViolations() {
    }

    public static boolean isViolationOf(DataIntegrityViolationException ex, String... constraintNames) {
        Set<String> names = Set.of(constraintNames);
        for (Throwable cause = ex; cause != null; cause = cause.getCause()) {
            if (cause instanceof ConstraintViolationException violation && violation.getConstraintName() != null) {
                return names.contains(violation.getConstraintName());
            }
            if (cause instanceof PSQLException psql && psql.getServerErrorMessage() != null
                    && psql.getServerErrorMessage().getConstraint() != null) {
                return names.contains(psql.getServerErrorMessage().getConstraint());
            }
        }
        return false;
    }
}
