package com.planplaytogether.itinerary.domain;

import java.time.LocalDate;
import java.time.LocalTime;

/** When an event happens: {@code dayDate} null = Ideas; times are local to the plan, both optional. */
public record EventSchedule(LocalDate dayDate, LocalTime startTime, LocalTime endTime) {
}
