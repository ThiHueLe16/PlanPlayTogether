package com.planplaytogether.media.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.Mockito.doAnswer;

import com.planplaytogether.ApiTestSupport;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

/** The cleanup job's failure isolation: bad rows and keys S3 refuses must not stop the rest. */
class MediaCleanupIT extends ApiTestSupport {

    @Autowired
    private MediaCleanupService cleanup;

    @MockitoSpyBean
    private ObjectStorage storage;

    @Test
    void aReferencedButUnattachedRowIsSkippedAndTheRestStillRuns() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        UUID eventId = UUID.randomUUID();
        jdbc.update("INSERT INTO itinerary_events (id, plan_id, title, created_by) VALUES (?, ?, 'Boat', ?)",
                eventId, planId, owner.id());
        UUID poison = upload(owner, "EVENT_PHOTO");
        UUID abandoned = upload(owner, "EVENT_PHOTO");
        // A (buggy) reference that skipped MediaLibrary.attach.
        jdbc.update("INSERT INTO event_photos (id, event_id, media_id, uploaded_by) VALUES (?, ?, ?, ?)",
                UUID.randomUUID(), eventId, poison, owner.id());
        jdbc.update("UPDATE media_objects SET created_at = now() - interval '2 days' WHERE id IN (?, ?)",
                poison, abandoned);
        String abandonedKey = key(abandoned);

        cleanup.run();

        assertThat(rows(poison)).isOne();
        assertThat(rows(abandoned)).isZero();
        assertThat(queued(abandonedKey)).isFalse();   // the queue was still drained
        assertThat(storage.head(abandonedKey)).isEmpty();
        jdbc.update("DELETE FROM event_photos WHERE media_id = ?", poison);
    }

    @Test
    void keysS3RefusesStayQueuedAndSinkBehindOthers() {
        String refused = "event-photo/refused-" + UUID.randomUUID();
        String fine = "event-photo/fine-" + UUID.randomUUID();
        jdbc.update("""
                INSERT INTO media_deletions (object_key, queued_at) VALUES (?, now() - interval '1 hour'), (?, now())""",
                refused, fine);
        doAnswer(call -> {
            List<String> keys = call.getArgument(0);
            call.callRealMethod();
            return keys.contains(refused) ? Set.of(refused) : Set.of();
        }).when(storage).delete(anyList());

        cleanup.run();

        assertThat(queued(fine)).isFalse();
        assertThat(queued(refused)).isTrue();
        assertThat(jdbc.queryForObject("SELECT attempts FROM media_deletions WHERE object_key = ?", Integer.class,
                refused)).isPositive();
        jdbc.update("DELETE FROM media_deletions WHERE object_key = ?", refused);
    }

    private String key(UUID mediaId) {
        return jdbc.queryForObject("SELECT object_key FROM media_objects WHERE id = ?", String.class, mediaId);
    }

    private long rows(UUID mediaId) {
        return jdbc.queryForObject("SELECT count(*) FROM media_objects WHERE id = ?", Long.class, mediaId);
    }

    private boolean queued(String key) {
        return jdbc.queryForObject("SELECT count(*) FROM media_deletions WHERE object_key = ?", Long.class, key) > 0;
    }
}
