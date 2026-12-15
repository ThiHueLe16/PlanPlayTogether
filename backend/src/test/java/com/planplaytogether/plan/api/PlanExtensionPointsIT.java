package com.planplaytogether.plan.api;

import com.planplaytogether.ApiTestSupport;
import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.plan.OpenBalance;
import com.planplaytogether.plan.PlanBalances;
import com.planplaytogether.plan.PlanContentCounter;
import com.planplaytogether.plan.PlanContentKind;
import com.planplaytogether.plan.PlanDebt;
import com.planplaytogether.plan.PlanMediaKeys;
import com.planplaytogether.plan.PlanPurgedEvent;
import com.planplaytogether.plan.service.PlanPurgeService;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.event.ApplicationEvents;
import org.springframework.test.context.event.RecordApplicationEvents;

/**
 * Plan behaviour that depends on other modules (expense, itinerary, chat, media) through the extension points plan
 * declares. They are mocked here; unstubbed calls answer empty lists/maps (= nothing there, all settled).
 */
@RecordApplicationEvents
class PlanExtensionPointsIT extends ApiTestSupport {

    @MockitoBean
    private PlanBalances balances;

    /** One of several counters (expense and chat report their own kinds); this one stands in for itinerary. */
    @MockitoBean(name = "itineraryContentCounter")
    private PlanContentCounter contentCounter;

    @MockitoBean
    private PlanMediaKeys mediaKeys;

    @Autowired
    private PlanPurgeService purger;

    @Autowired
    private ApplicationEvents events;

    @Test
    void leavingWithAnOpenBalanceIsRejectedWithTheBalances() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        when(balances.openBalances(eq(planId), eq(member.id())))
                .thenReturn(List.of(new OpenBalance(owner.id(), -1250)));

        postAs(member, "/api/v1/plans/" + planId + "/leave", null)
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("MEMBER_HAS_OPEN_BALANCE"))
                .andExpect(jsonPath("$.details.balances[0].with.id").value(owner.id().toString()))
                .andExpect(jsonPath("$.details.balances[0].net.amountMinor").value(-1250))
                .andExpect(jsonPath("$.details.balances[0].net.currency").value("EUR"));
        expectError(deleteAs(owner, "/api/v1/plans/" + planId + "/members/" + member.id()), 409,
                "MEMBER_HAS_OPEN_BALANCE");

        getAs(member, "/api/v1/plans/" + planId).andExpect(status().isOk());
    }

    @Test
    void settledMembersMayLeave() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        when(balances.openBalances(any(), any())).thenReturn(List.of());

        postAs(member, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
    }

    @Test
    void deletionPreviewShowsContentAndOpenBalances() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        TestUser left = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        join(owner, planId, left);
        postAs(left, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        when(contentCounter.countByKind(planId)).thenReturn(Map.of(
                PlanContentKind.EVENTS, 4L, PlanContentKind.PHOTOS, 7L, PlanContentKind.MESSAGES, 120L));
        when(balances.openDebts(planId)).thenReturn(List.of(new PlanDebt(member.id(), owner.id(), 2550),
                new PlanDebt(left.id(), owner.id(), 100)));

        getAs(owner, "/api/v1/plans/" + planId + "/deletion-preview")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.eventCount").value(4))
                .andExpect(jsonPath("$.photoCount").value(7))
                .andExpect(jsonPath("$.expenseCount").value(0))
                .andExpect(jsonPath("$.messageCount").value(120))
                .andExpect(jsonPath("$.openBalances[0].from.id").value(member.id().toString()))
                .andExpect(jsonPath("$.openBalances[0].from.isFormerMember").value(false))
                .andExpect(jsonPath("$.openBalances[0].to.id").value(owner.id().toString()))
                .andExpect(jsonPath("$.openBalances[0].amount.amountMinor").value(2550))
                .andExpect(jsonPath("$.openBalances[0].amount.currency").value("EUR"))
                .andExpect(jsonPath("$.openBalances[1].from.isFormerMember").value(true));

        // open balances are shown, they do not block the deletion
        deletePlan(owner, planId, "Munich Weekend").andExpect(status().isOk());
    }

    @Test
    void purgeHandsTheMediaKeysToTheEvent() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        when(mediaKeys.objectKeysOf(planId)).thenReturn(List.of("plans/a.jpg", "plans/b.jpg"));
        deletePlan(owner, planId, "Munich Weekend").andExpect(status().isOk());
        jdbc.update("UPDATE plans SET purge_after = now() - interval '1 second' WHERE id = ?", planId);

        purger.purgeDue();

        assertThat(events.stream(PlanPurgedEvent.class))
                .contains(new PlanPurgedEvent(planId, List.of("plans/a.jpg", "plans/b.jpg")));
    }
}
