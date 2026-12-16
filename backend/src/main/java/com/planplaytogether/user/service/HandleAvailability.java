package com.planplaytogether.user.service;

/** Whether a (normalized) handle can be taken by the caller; their own current handle counts as available. */
public record HandleAvailability(String handle, boolean available) {
}
