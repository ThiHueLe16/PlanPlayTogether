package com.planplaytogether.user;

/**
 * What other plan members may see of a user: their {@link UserSummary} plus the payment note ("PayPal: anna@…")
 * that helps them settle up. Never contact details (email, phone) or the bio.
 */
public record PublicProfile(UserSummary summary, String paymentNote) {
}
