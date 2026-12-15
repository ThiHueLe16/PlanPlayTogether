package com.planplaytogether.common.idempotency;

import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Marks a POST handler as idempotent (contract §1, "(idem)"): it requires an {@code Idempotency-Key} header and
 * {@link IdempotencyFilter} makes the handler and the stored response one transaction.
 */
@Documented
@Target(ElementType.METHOD)
@Retention(RetentionPolicy.RUNTIME)
public @interface Idempotent {
}
