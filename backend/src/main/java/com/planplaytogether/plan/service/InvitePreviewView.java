package com.planplaytogether.plan.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.user.UserSummary;
import java.time.LocalDate;
import java.util.UUID;

/** {@code GET /invites/{tokenOrCode}}: what the invitee sees before joining. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record InvitePreviewView(
        UUID planId,
        String planTitle,
        String destination,
        LocalDate startDate,
        LocalDate endDate,
        String coverUrl,
        UserSummary inviter,
        long memberCount,
        boolean alreadyMember) {
}
