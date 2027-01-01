package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.domain.MemberStatus;
import com.planplaytogether.plan.repository.PlanAccessRow;
import com.planplaytogether.plan.repository.PlanMemberRepository;
import com.planplaytogether.plan.repository.PlanRepository;
import java.util.EnumSet;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Implements the exported membership checks with one query (plan ⟕ my membership). {@code noRollbackFor}: a
 * refused check must not mark a caller's surrounding transaction rollback-only.
 */
@Service
@Transactional(readOnly = true, noRollbackFor = DomainException.class)
public class PlanAccessService implements PlanAccessGuard, PlanMembershipQuery {

    private final PlanRepository plans;
    private final PlanMemberRepository members;

    public PlanAccessService(PlanRepository plans, PlanMemberRepository members) {
        this.plans = plans;
        this.members = members;
    }

    @Override
    public PlanAccess requireActiveMember(UUID planId, UUID userId) {
        PlanAccessRow row = plans.findAccess(planId, userId)
                .filter(found -> found.deletedAt() == null)
                .orElseThrow(() -> new DomainException(ErrorCode.PLAN_NOT_FOUND, "This plan does not exist."));
        if (row.status() != MemberStatus.ACTIVE) {
            throw new DomainException(ErrorCode.NOT_PLAN_MEMBER, "You are not a member of this plan.");
        }
        return new PlanAccess(planId, userId, row.currency(), row.startDate(), row.endDate(), row.role());
    }

    /** Needs the caller's read-write transaction: PostgreSQL refuses row locks in read-only ones. */
    @Override
    @Transactional(propagation = Propagation.MANDATORY, noRollbackFor = DomainException.class)
    public PlanAccess lockForContentChange(UUID planId, UUID userId) {
        plans.lockShared(planId);   // then check membership as it is after any change we waited for
        return requireActiveMember(planId, userId);
    }

    @Override
    public PlanAccess requireOwner(UUID planId, UUID userId) {
        PlanAccess access = requireActiveMember(planId, userId);
        if (access.role() != PlanRole.OWNER) {
            throw new DomainException(ErrorCode.FORBIDDEN, "Only the plan owner can do this.");
        }
        return access;
    }

    @Override
    public Set<UUID> activeMemberIds(UUID planId) {
        return members.findUserIds(planId, EnumSet.of(MemberStatus.ACTIVE));
    }

    @Override
    public Set<UUID> formerMemberIds(UUID planId) {
        return members.findUserIds(planId, EnumSet.of(MemberStatus.LEFT, MemberStatus.REMOVED));
    }

    @Override
    public boolean isGuest(UUID planId, UUID userId) {
        return members.isGuest(planId, userId);
    }
}
