package com.planplaytogether.fx.api;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.expense.api.ExpenseApiTestSupport;
import com.planplaytogether.fx.service.FxProviderUnavailableException;
import com.planplaytogether.fx.service.FxRateProvider;
import com.planplaytogether.fx.service.ProviderRate;
import java.math.BigDecimal;
import java.time.Instant;
import com.jayway.jsonpath.JsonPath;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

class FxControllerIT extends ExpenseApiTestSupport {

    private static final Instant AS_OF = Instant.parse("2026-12-15T15:00:00Z");

    @MockitoBean
    private FxRateProvider provider;

    @Autowired
    private StringRedisTemplate redis;

    @BeforeEach
    void clearCache() {
        var keys = redis.keys("fx:rate:*");
        if (keys != null && !keys.isEmpty()) {
            redis.delete(keys);
        }
    }

    @Test
    void suggestsTheRoundedRateAndServesRepeatsFromTheCache() throws Exception {
        TestUser user = newUser();
        when(provider.latest("JPY", "EUR"))
                .thenReturn(Optional.of(new ProviderRate(new BigDecimal("0.006183745"), "ECB", AS_OF)));

        for (int i = 0; i < 2; i++) {
            getAs(user, "/api/v1/fx/suggested-rate?from=JPY&to=EUR")
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.from").value("JPY"))
                    .andExpect(jsonPath("$.to").value("EUR"))
                    .andExpect(jsonPath("$.rate").value("0.00618374"))
                    .andExpect(jsonPath("$.source").value("ECB"))
                    .andExpect(jsonPath("$.asOf").value("2026-12-15T15:00:00Z"));
        }
        verify(provider, times(1)).latest("JPY", "EUR");
    }

    @Test
    void theSuggestionCanBeEchoedIntoAnExpenseUnchanged() throws Exception {
        TestUser user = newUser();
        UUID planId = createPlan(user);   // EUR
        when(provider.latest("JPY", "EUR"))
                .thenReturn(Optional.of(new ProviderRate(new BigDecimal("0.006183745"), "ECB", AS_OF)));
        String suggestion = getAs(user, "/api/v1/fx/suggested-rate?from=JPY&to=EUR")
                .andReturn().getResponse().getContentAsString();
        String rate = JsonPath.read(suggestion, "$.rate");
        String asOf = JsonPath.read(suggestion, "$.asOf");

        createExpense(user, planId, """
                {"title":"Ramen","paidBy":"%s","original":{"amountMinor":3000,"currency":"JPY"},
                 "fx":{"rate":"%s","source":"SUGGESTED","asOf":"%s"},
                 "splitType":"EQUAL","participants":[{"userId":"%s"}]}"""
                .formatted(user.id(), rate, asOf, user.id()))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.fx.rate").value("0.00618374"))
                .andExpect(jsonPath("$.fx.source").value("SUGGESTED"))
                .andExpect(jsonPath("$.fx.asOf").value("2026-12-15T15:00:00Z"))
                .andExpect(jsonPath("$.amount.amountMinor").value(1855));   // 3000 × 0.00618374 × 100 = 1855.122
    }

    @Test
    void noRateIs204() throws Exception {
        TestUser user = newUser();
        when(provider.latest("VND", "EUR")).thenReturn(Optional.empty());
        when(provider.latest("USD", "EUR")).thenThrow(new FxProviderUnavailableException("down", null));

        getAs(user, "/api/v1/fx/suggested-rate?from=VND&to=EUR")
                .andExpect(status().isNoContent())
                .andExpect(content().string(""));
        getAs(user, "/api/v1/fx/suggested-rate?from=USD&to=EUR").andExpect(status().isNoContent());
        getAs(user, "/api/v1/fx/suggested-rate?from=USD&to=EUR").andExpect(status().isNoContent());
        verify(provider, times(1)).latest("USD", "EUR");   // the failure is remembered briefly
    }

    @Test
    void currenciesAreValidated() throws Exception {
        TestUser user = newUser();
        expectFieldError(getAs(user, "/api/v1/fx/suggested-rate?to=EUR"), "from");
        expectFieldError(getAs(user, "/api/v1/fx/suggested-rate?from=JPY"), "to");
        expectFieldError(getAs(user, "/api/v1/fx/suggested-rate?from=jpy&to=EUR"), "from");
        expectFieldError(getAs(user, "/api/v1/fx/suggested-rate?from=EUR&to=EUR"), "to");
        verify(provider, never()).latest(any(), any());
    }

    @Test
    void requiresSignIn() throws Exception {
        mvc.perform(get("/api/v1/fx/suggested-rate?from=JPY&to=EUR"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
    }
}
