package com.planplaytogether.itinerary.repository;

import java.util.UUID;

/** An event id and its title. */
public record EventTitleRow(UUID id, String title) {
}
