package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.expense.repository.SettlementRepository;
import com.planplaytogether.expense.repository.SettlementRow;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.media.MediaUrls;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** Builds settlement views with one batch each for people, former members and proof URLs (no N+1). */
@Component
public class SettlementViewAssembler {

    private final SettlementRepository settlements;
    private final UserAccounts users;
    private final PlanMembershipQuery memberships;
    private final MediaLibrary media;

    public SettlementViewAssembler(SettlementRepository settlements, UserAccounts users,
            PlanMembershipQuery memberships, MediaLibrary media) {
        this.settlements = settlements;
        this.users = users;
        this.memberships = memberships;
        this.media = media;
    }

    public SettlementView one(UUID planId, UUID settlementId) {
        SettlementRow row = settlements.findRow(settlementId).orElseThrow(SettlementService::notFound);
        return views(planId, List.of(row)).getFirst();
    }

    public List<SettlementView> views(UUID planId, List<SettlementRow> rows) {
        if (rows.isEmpty()) {
            return List.of();
        }
        Set<UUID> people = new HashSet<>();
        rows.forEach(row -> {
            people.add(row.fromUser());
            people.add(row.toUser());
        });
        Map<UUID, UserSummary> summaries = users.summariesOf(people);
        Set<UUID> former = memberships.formerMemberIds(planId);
        Map<UUID, MediaUrls> proofs = media.urlsOf(rows.stream().map(SettlementRow::proofMediaId).toList());
        return rows.stream().map(row -> {
            MediaUrls proof = proofs.get(row.proofMediaId());
            return new SettlementView(row.id(),
                    summaries.get(row.fromUser()).asFormerMember(former.contains(row.fromUser())),
                    summaries.get(row.toUser()).asFormerMember(former.contains(row.toUser())),
                    Money.of(row.amountMinor(), row.currency()),
                    proof == null ? null : proof.url(),
                    row.note(), row.status().name(), row.rejectReason(), row.createdAt(), row.decidedAt(),
                    row.version());
        }).toList();
    }
}
