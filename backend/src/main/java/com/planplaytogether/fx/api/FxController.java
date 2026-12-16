package com.planplaytogether.fx.api;

import com.planplaytogether.fx.api.dto.SuggestedRateResponse;
import com.planplaytogether.fx.service.SuggestedRateService;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Suggested exchange rates (contract §8); any signed-in user. */
@RestController
@RequestMapping("/api/v1/fx")
public class FxController {

    private final SuggestedRateService rates;

    public FxController(SuggestedRateService rates) {
        this.rates = rates;
    }

    /** {@code 200} with a rate, or {@code 204} when none is available. Missing params → field errors from the service. */
    @GetMapping("/suggested-rate")
    public ResponseEntity<SuggestedRateResponse> suggestedRate(@RequestParam(required = false) String from,
            @RequestParam(required = false) String to) {
        return rates.suggest(from, to)
                .map(SuggestedRateResponse::from)
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.noContent().build());
    }
}
