/**
 * Shared infrastructure used by every module: money and FX math, error envelope, security (JWT), idempotency, cursor pagination, domain events and storage. Contains no business features.
 */
@ApplicationModule(displayName = "Common", type = ApplicationModule.Type.OPEN)
package com.planplaytogether.common;

import org.springframework.modulith.ApplicationModule;
