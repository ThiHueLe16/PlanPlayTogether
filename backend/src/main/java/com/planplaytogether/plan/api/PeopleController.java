package com.planplaytogether.plan.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.plan.service.PeopleService;
import com.planplaytogether.plan.service.PersonProfileView;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * {@code GET /users/{userId}} (contract §4). Lives in the plan module because visibility depends on shared plans;
 * the literal {@code /users/me} and {@code /users/handle-availability} routes ({@code UserController}) take
 * precedence over this pattern.
 */
@RestController
@RequestMapping("/api/v1/users")
public class PeopleController {

    private final PeopleService people;

    public PeopleController(PeopleService people) {
        this.people = people;
    }

    @GetMapping("/{userId}")
    public PersonProfileView profile(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID userId) {
        return people.profileOf(currentUser.id(), userId);
    }
}
