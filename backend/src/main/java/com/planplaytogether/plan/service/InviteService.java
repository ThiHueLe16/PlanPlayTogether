package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.security.SecretGenerator;
import com.planplaytogether.common.security.TokenHasher;
import com.planplaytogether.plan.MemberJoinedEvent;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.domain.MemberStatus;
import com.planplaytogether.plan.domain.PlanInvite;
import com.planplaytogether.plan.domain.PlanMember;
import com.planplaytogether.plan.domain.PlanMemberKey;
import com.planplaytogether.plan.repository.MembershipStateRow;
import com.planplaytogether.plan.repository.PlanDetailRow;
import com.planplaytogether.plan.repository.PlanInviteRepository;
import com.planplaytogether.plan.repository.PlanMemberRepository;
import com.planplaytogether.plan.repository.PlanRepository;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Invites (contract §6). The URL token is shown once and stored only as SHA-256; the join code is stored as is.
 * <p>Accept is idempotent (already ACTIVE → same answer, no use taken). A member who LEFT is reactivated by any valid
 * invite; a REMOVED member only by an invite created after their removal ({@code 403 INVITE_NOT_VALID_FOR_USER}).
 * The plan row is locked during accept, so concurrent accepts and leaves on one plan are serialized, and uses are
 * taken with an atomic UPDATE so {@code maxUses} holds. Expired and used-up invites both answer
 * {@code 410 INVITE_EXPIRED}.
 */
@Service
public class InviteService {

    private final PlanRepository plans;
    private final PlanMemberRepository members;
    private final PlanInviteRepository invites;
    private final PlanAccessGuard access;
    private final PlanViewAssembler views;
    private final UserAccounts users;
    private final JoinCodeGenerator joinCodes;
    private final SecretGenerator secrets;
    private final TokenHasher hasher;
    private final PlanProperties properties;
    private final Clock clock;
    private final ApplicationEventPublisher events;
    private final InviteLookupLimiter lookupLimiter;

    public InviteService(PlanRepository plans, PlanMemberRepository members, PlanInviteRepository invites,
            PlanAccessGuard access, PlanViewAssembler views, UserAccounts users, JoinCodeGenerator joinCodes,
            SecretGenerator secrets, TokenHasher hasher, PlanProperties properties, Clock clock,
            ApplicationEventPublisher events, InviteLookupLimiter lookupLimiter) {
        this.events = events;
        this.lookupLimiter = lookupLimiter;
        this.plans = plans;
        this.members = members;
        this.invites = invites;
        this.access = access;
        this.views = views;
        this.users = users;
        this.joinCodes = joinCodes;
        this.secrets = secrets;
        this.hasher = hasher;
        this.properties = properties;
        this.clock = clock;
    }

    @Transactional
    public CreatedInviteView create(UUID planId, UUID userId, int expiresInHours, Integer maxUses) {
        access.requireActiveMember(planId, userId);
        Instant now = clock.instant();
        String token = secrets.urlSafeToken();
        PlanInvite invite = invites.save(new PlanInvite(planId, hasher.sha256Hex(token), uniqueJoinCode(), userId,
                now, now.plus(Duration.ofHours(expiresInHours)), maxUses));
        return new CreatedInviteView(invite.getId(), properties.inviteBaseUrl() + "/" + token, invite.getJoinCode(),
                invite.getExpiresAt(), invite.getMaxUses());
    }

    @Transactional(readOnly = true)
    public List<InviteView> listUsable(UUID planId, UUID userId) {
        access.requireActiveMember(planId, userId);
        return invites.findUsable(planId, clock.instant()).stream()
                .map(row -> new InviteView(row.id(), row.joinCode(), row.expiresAt(), row.useCount(), row.maxUses()))
                .toList();
    }

    /** Creator of the invite or the plan OWNER; revoking twice is fine. */
    @Transactional
    public void revoke(UUID planId, UUID userId, UUID inviteId) {
        PlanAccess member = access.requireActiveMember(planId, userId);
        PlanInvite invite = invites.findById(inviteId)
                .filter(found -> found.getPlanId().equals(planId))
                .orElseThrow(InviteService::notFound);
        if (!invite.getCreatedBy().equals(userId) && !member.isOwner()) {
            throw new DomainException(ErrorCode.FORBIDDEN, "Only the invite's creator or the plan owner can revoke it.");
        }
        invite.revoke(clock.instant());
    }

    @Transactional(readOnly = true)
    public InvitePreviewView preview(UUID userId, String tokenOrCode) {
        PlanInvite invite = resolve(userId, tokenOrCode);
        PlanDetailRow plan = plans.findDetail(invite.getPlanId()).orElseThrow(InviteService::notFound);
        Optional<MembershipStateRow> membership = members.findState(plan.id(), userId);
        boolean alreadyMember = membership.map(MembershipStateRow::isActive).orElse(false);
        if (!alreadyMember) {
            checkUsableBy(invite, membership, clock.instant());
        }
        boolean inviterActive = members.findState(plan.id(), invite.getCreatedBy())
                .map(MembershipStateRow::isActive).orElse(false);
        UserSummary inviter = Optional.ofNullable(users.summariesOf(List.of(invite.getCreatedBy()))
                        .get(invite.getCreatedBy()))
                .map(summary -> summary.asFormerMember(!inviterActive))
                .orElse(null);
        return new InvitePreviewView(plan.id(), plan.title(), plan.destination(), plan.startDate(),
                plan.endDate(), views.coverUrlOf(plan.coverMediaId()), inviter, members.countActive(plan.id()),
                alreadyMember);
    }

    @Transactional
    public PlanDetailView accept(UUID userId, String tokenOrCode) {
        PlanInvite invite = resolve(userId, tokenOrCode);
        UUID planId = invite.getPlanId();
        plans.findByIdForUpdate(planId).filter(plan -> !plan.isDeleted()).orElseThrow(InviteService::notFound);

        Optional<PlanMember> membership = members.findById(new PlanMemberKey(planId, userId));
        if (membership.map(PlanMember::isActive).orElse(false)) {
            return views.detail(userId, planId, membership.get().getRole());   // idempotent: nothing changes
        }
        Instant now = clock.instant();
        checkUsableBy(invite, membership.map(member -> new MembershipStateRow(member.getStatus(), member.getLeftAt())),
                now);
        if (invites.takeUse(invite.getId(), now) == 0) {
            // revoked, or its last use taken, since we read it
            throw invites.existsByIdAndRevokedAtIsNotNull(invite.getId()) ? revoked() : expired();
        }
        if (membership.isPresent()) {
            membership.get().rejoin(now);
        } else {
            members.save(PlanMember.join(planId, userId, PlanRole.MEMBER, now));
        }
        members.flush();
        events.publishEvent(new MemberJoinedEvent(planId, userId, now));
        return views.detail(userId, planId, PlanRole.MEMBER);
    }

    private void checkUsableBy(PlanInvite invite, Optional<MembershipStateRow> membership, Instant now) {
        boolean removedBeforeInvite = membership
                .filter(member -> member.status() == MemberStatus.REMOVED)
                .map(member -> !invite.getCreatedAt().isAfter(member.leftAt()))
                .orElse(false);
        if (removedBeforeInvite) {
            throw new DomainException(ErrorCode.INVITE_NOT_VALID_FOR_USER,
                    "You were removed from this plan. Ask a member for a new invite.");
        }
        if (invite.isRevoked()) {
            throw revoked();
        }
        if (invite.isUsedUpOrExpiredAt(now)) {
            throw expired();
        }
    }

    /** Unknown codes and tokens count against the user's guessing limit ({@link InviteLookupLimiter}). */
    private PlanInvite resolve(UUID userId, String tokenOrCode) {
        lookupLimiter.check(userId);
        String joinCode = joinCodes.asJoinCode(tokenOrCode);
        Optional<PlanInvite> invite = joinCode != null
                ? invites.findByJoinCode(joinCode)
                : invites.findByTokenHash(hasher.sha256Hex(tokenOrCode.strip()));
        if (invite.isEmpty()) {
            lookupLimiter.recordFailure(userId);
            throw notFound();
        }
        return invite.get();
    }

    /**
     * Regenerates on the (≈ 10^-12) chance of a clash with an existing code. Two creates racing for the same new code
     * would make the second fail on the unique index (a 500 the client can retry): not worth a savepoint.
     */
    private String uniqueJoinCode() {
        String code = joinCodes.next();
        while (invites.existsByJoinCode(code)) {
            code = joinCodes.next();
        }
        return code;
    }

    private static DomainException notFound() {
        return new DomainException(ErrorCode.INVITE_NOT_FOUND, "This invite does not exist.");
    }

    private static DomainException revoked() {
        return new DomainException(ErrorCode.INVITE_REVOKED, "This invite was revoked.");
    }

    private static DomainException expired() {
        return new DomainException(ErrorCode.INVITE_EXPIRED, "This invite has expired or has been used up.");
    }
}
