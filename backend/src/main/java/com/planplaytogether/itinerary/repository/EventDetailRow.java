package com.planplaytogether.itinerary.repository;

import com.planplaytogether.itinerary.domain.EventLink;
import java.util.List;
import java.util.UUID;

/** The detail-only columns of a non-deleted event. */
public record EventDetailRow(String notes, List<EventLink> links, UUID createdBy) {
}
