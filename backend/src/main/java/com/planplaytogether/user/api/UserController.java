package com.planplaytogether.user.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserProfile;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** User endpoints (contract §4). Only {@code GET /users/me} so far; profile editing follows. */
@RestController
@RequestMapping("/api/v1/users")
public class UserController {

    private final UserAccounts accounts;

    public UserController(UserAccounts accounts) {
        this.accounts = accounts;
    }

    @GetMapping("/me")
    public UserProfile me(@AuthenticationPrincipal CurrentUser currentUser) {
        return accounts.profileOf(currentUser.id());
    }
}
