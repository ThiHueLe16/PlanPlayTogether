package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.plan.repository.PlanMemberRepository;
import com.planplaytogether.user.UserAccounts;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Other people's profiles (contract §4): visible only to someone who shares an active, non-deleted plan with them
 * (or to themselves). Everyone else gets the same {@code 404 USER_NOT_FOUND} as for an unknown id, so the endpoint
 * cannot be used to find out whether an account exists.
 */
@Service
public class PeopleService {

    private final PlanMemberRepository members;
    private final UserAccounts users;

    public PeopleService(PlanMemberRepository members, UserAccounts users) {
        this.members = members;
        this.users = users;
    }

    @Transactional(readOnly = true)
    public PersonProfileView profileOf(UUID viewerId, UUID userId) {
        if (!viewerId.equals(userId) && !members.shareActivePlan(viewerId, userId)) {
            throw notFound();
        }
        return users.publicProfileOf(userId).map(PersonProfileView::of).orElseThrow(PeopleService::notFound);
    }

    private static DomainException notFound() {
        return new DomainException(ErrorCode.USER_NOT_FOUND, "This user does not exist.");
    }
}
