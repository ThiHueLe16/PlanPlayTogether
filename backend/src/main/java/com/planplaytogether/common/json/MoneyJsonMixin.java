package com.planplaytogether.common.json;

import com.fasterxml.jackson.annotation.JsonIgnore;
import com.planplaytogether.common.money.Money;
import org.springframework.boot.jackson.JacksonMixin;

/**
 * JSON shape of {@link Money} (contract §1: {@code {"amountMinor", "currency"}}) without touching the framework-free
 * financial core: hides the {@code isZero/isPositive/isNegative} helpers that Jackson would otherwise emit as
 * {@code zero/positive/negative}.
 */
@JacksonMixin(Money.class)
abstract class MoneyJsonMixin {

    @JsonIgnore
    abstract boolean isZero();

    @JsonIgnore
    abstract boolean isPositive();

    @JsonIgnore
    abstract boolean isNegative();
}
