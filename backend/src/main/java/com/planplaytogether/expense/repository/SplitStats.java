package com.planplaytogether.expense.repository;

/** Per expense: how many participants, and the caller's share ({@code null} if not a participant). */
public record SplitStats(int participantCount, Long myShareMinor) {
}
