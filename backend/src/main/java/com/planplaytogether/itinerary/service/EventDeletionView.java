package com.planplaytogether.itinerary.service;

/** {@code DELETE /events/{eventId}}: what happened to the event's expenses and photos. */
public record EventDeletionView(int movedExpenseCount, int deletedExpenseCount, int deletedPhotoCount) {
}
