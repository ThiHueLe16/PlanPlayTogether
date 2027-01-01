package com.planplaytogether.plan.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import com.planplaytogether.user.PublicProfile;
import java.util.UUID;

/** {@code GET /users/{userId}}: the {@code UserSummary} fields plus {@code paymentNote} (contract §4). */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record PersonProfileView(UUID id, String handle, String displayName, String avatarUrl,
        @JsonProperty("isFormerMember") boolean isFormerMember, String paymentNote,
        @JsonProperty("isGuest") @JsonInclude(JsonInclude.Include.NON_DEFAULT) boolean isGuest) {

    static PersonProfileView of(PublicProfile profile) {
        var summary = profile.summary();
        return new PersonProfileView(summary.id(), summary.handle(), summary.displayName(), summary.avatarUrl(),
                false, profile.paymentNote(), summary.isGuest());
    }
}
