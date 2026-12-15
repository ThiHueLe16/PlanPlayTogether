package com.planplaytogether.plan.api;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.plan.OpenBalance;
import com.planplaytogether.plan.PlanBalances;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

/**
 * Leave/remove with open balances. {@link PlanBalances} is implemented by the expense module (not built yet), so it is
 * mocked here; unstubbed calls answer an empty list (= everything settled).
 */
class PlanMemberOpenBalanceIT extends PlanApiTestSupport {

    @MockitoBean
    private PlanBalances balances;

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
}
