/**
 * Push notifications: devices register their token, members can mute a plan, and domain events of the other modules
 * (chat messages, expenses, payments, itinerary, members) queue one notification per recipient device in
 * {@code push_outbox}, sent by {@code PushDispatchJob} through the configured {@code PushSender}
 * ({@code ppt.push.provider}: none | log; APNs later).
 */
@ApplicationModule(displayName = "Notification")
package com.planplaytogether.notification;

import org.springframework.modulith.ApplicationModule;
