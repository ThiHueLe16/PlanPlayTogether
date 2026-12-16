package com.planplaytogether.user.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserProfile;
import com.planplaytogether.user.api.dto.HandleAvailabilityResponse;
import com.planplaytogether.user.api.dto.UpdateProfileRequest;
import com.planplaytogether.user.service.ProfileChanges;
import com.planplaytogether.user.service.UserProfileService;
import jakarta.validation.Valid;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * The signed-in user's own profile (contract §4). {@code GET /users/{userId}} lives in the plan module
 * ({@code PeopleController}): who may see whom depends on shared plans.
 */
@RestController
@RequestMapping("/api/v1/users")
public class UserController {

    private final UserAccounts accounts;
    private final UserProfileService profiles;

    public UserController(UserAccounts accounts, UserProfileService profiles) {
        this.accounts = accounts;
        this.profiles = profiles;
    }

    @GetMapping("/me")
    public UserProfile me(@AuthenticationPrincipal CurrentUser currentUser) {
        return accounts.profileOf(currentUser.id());
    }

    @PatchMapping("/me")
    public UserProfile updateMe(@AuthenticationPrincipal CurrentUser currentUser,
            @Valid @RequestBody UpdateProfileRequest request) {
        return profiles.update(currentUser.id(), new ProfileChanges(request.handle(), request.displayName(),
                request.bio(), request.paymentNote(), request.avatarMediaId()));
    }

    @GetMapping("/handle-availability")
    public HandleAvailabilityResponse handleAvailability(@AuthenticationPrincipal CurrentUser currentUser,
            @RequestParam(required = false) String handle) {   // missing → field error "handle" from the service
        return HandleAvailabilityResponse.from(profiles.availability(currentUser.id(), handle));
    }
}
