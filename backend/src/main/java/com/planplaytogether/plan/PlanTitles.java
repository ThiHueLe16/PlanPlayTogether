package com.planplaytogether.plan;

import java.util.Collection;
import java.util.Map;
import java.util.UUID;

/** Plan titles for texts other modules write (push notifications); also of deleted plans until they are purged. */
public interface PlanTitles {

    /** One query; purged or unknown ids are absent. */
    Map<UUID, String> titlesOf(Collection<UUID> planIds);
}
