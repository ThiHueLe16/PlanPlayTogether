package com.planplaytogether.user;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import java.util.UUID;

/**
 * The contract's {@code UserSummary} (§2): how a person is shown to others. No contact details.
 * {@code isFormerMember} depends on the plan context, so the user module always returns {@code false} and plan-aware
 * callers use {@link #asFormerMember(boolean)}. {@code avatarUrl} is filled in once the media module exists.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record UserSummary(
        UUID id,
        String handle,
        String displayName,
        String avatarUrl,
        @JsonProperty("isFormerMember") boolean isFormerMember) {

    public UserSummary asFormerMember(boolean formerMember) {
        return formerMember == isFormerMember ? this
                : new UserSummary(id, handle, displayName, avatarUrl, formerMember);
    }
}
