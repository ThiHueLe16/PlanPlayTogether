/**
 * Plans, memberships (join, leave, remove, transfer ownership), invite links and join codes, plan deletion with 30-day restore. Exports PlanAccessGuard
 * (+ PlanAccess, PlanRole) and PlanMembershipQuery, and declares the extension points PlanBalances (expense),
 * PlanUnreadCounts (chat) and PlanScheduleGuard (itinerary) that later modules implement.
 */
@ApplicationModule(displayName = "Plan")
package com.planplaytogether.plan;

import org.springframework.modulith.ApplicationModule;
