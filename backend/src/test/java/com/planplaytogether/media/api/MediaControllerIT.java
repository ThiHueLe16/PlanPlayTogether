package com.planplaytogether.media.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.ApiTestSupport;
import com.planplaytogether.media.service.MediaCleanupService;
import com.planplaytogether.media.service.ObjectStorage;
import java.net.URI;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

class MediaControllerIT extends ApiTestSupport {

    @Autowired
    private MediaCleanupService cleanup;

    @Autowired
    private ObjectStorage storage;

    @Test
    void uploadFlowGivesAReadyMediaWithADownloadUrl() throws Exception {
        TestUser user = newUser();
        postAs(user, "/api/v1/media/uploads", """
                {"kind":"AVATAR","contentType":"image/png","sizeBytes":%d}""".formatted(PNG.length))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.mediaId").isNotEmpty())
                .andExpect(jsonPath("$.method").value("PUT"))
                .andExpect(jsonPath("$.headers['Content-Type']").value("image/png"))
                .andExpect(jsonPath("$.uploadUrl").isNotEmpty())
                .andExpect(jsonPath("$.expiresAt").isNotEmpty());

        UUID pending = uploadOnly(user, "AVATAR", PNG);
        TestUser other = newUser();
        expectError(postAs(other, "/api/v1/media/" + pending + "/complete", null), 404, "MEDIA_NOT_FOUND");

        String done = postAs(user, "/api/v1/media/" + pending + "/complete", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.mediaId").value(pending.toString()))
                .andExpect(jsonPath("$.status").value("READY"))
                .andExpect(jsonPath("$.thumbUrl").doesNotExist())
                .andReturn().getResponse().getContentAsString();
        HttpResponse<byte[]> download = HTTP.send(HttpRequest.newBuilder(URI.create(JsonPath.read(done, "$.url")))
                .GET().build(), HttpResponse.BodyHandlers.ofByteArray());
        assertThat(download.statusCode()).isEqualTo(200);
        assertThat(download.body()).isEqualTo(PNG);

        // Completing again answers the same.
        postAs(user, "/api/v1/media/" + pending + "/complete", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("READY"));
    }

    @Test
    void completeChecksTheStoredObject() throws Exception {
        TestUser user = newUser();
        String ticket = postAs(user, "/api/v1/media/uploads", """
                {"kind":"RECEIPT","contentType":"image/png","sizeBytes":100}""")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String mediaId = JsonPath.read(ticket, "$.mediaId");

        expectError(postAs(user, "/api/v1/media/" + mediaId + "/complete", null), 422, "MEDIA_NOT_READY");

        // A body of another size does not match the signed upload, or the declared size on completion.
        HttpResponse<String> put = HTTP.send(HttpRequest.newBuilder(URI.create(JsonPath.read(ticket, "$.uploadUrl")))
                .header("Content-Type", "image/png")
                .PUT(HttpRequest.BodyPublishers.ofByteArray(PNG)).build(), HttpResponse.BodyHandlers.ofString());
        if (put.statusCode() == 200) {
            expectError(postAs(user, "/api/v1/media/" + mediaId + "/complete", null), 422, "MEDIA_NOT_READY");
        } else {
            assertThat(put.statusCode()).isBetween(400, 499);
        }
    }

    @Test
    void theUploadUrlOnlyTakesTheDeclaredTypeAndCannotSwapCompletedBytes() throws Exception {
        TestUser user = newUser();
        String ticket = postAs(user, "/api/v1/media/uploads", """
                {"kind":"PROOF","contentType":"image/png","sizeBytes":%d}""".formatted(PNG.length))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        URI uploadUrl = URI.create(JsonPath.read(ticket, "$.uploadUrl"));
        String mediaId = JsonPath.read(ticket, "$.mediaId");

        HttpResponse<String> wrongType = HTTP.send(HttpRequest.newBuilder(uploadUrl).header("Content-Type", "image/jpeg")
                .PUT(HttpRequest.BodyPublishers.ofByteArray(PNG)).build(), HttpResponse.BodyHandlers.ofString());
        assertThat(wrongType.statusCode()).isEqualTo(403);

        put(uploadUrl, PNG);
        String done = postAs(user, "/api/v1/media/" + mediaId + "/complete", null)
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(jdbc.queryForObject("SELECT object_key FROM media_objects WHERE id = ?::uuid", String.class,
                mediaId)).isEqualTo("proof/" + mediaId);

        // Re-using the still-valid upload URL does not change the completed file.
        byte[] other = PNG.clone();
        other[other.length - 5] ^= 1;
        put(uploadUrl, other);
        HttpResponse<byte[]> download = HTTP.send(HttpRequest.newBuilder(URI.create(JsonPath.read(done, "$.url")))
                .GET().build(), HttpResponse.BodyHandlers.ofByteArray());
        assertThat(download.body()).isEqualTo(PNG);
        assertThat(queued("upload/" + mediaId)).isTrue();
    }

    @Test
    void noReferencedUploadIsLeftUnattached() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        patchAs(owner, "/api/v1/users/me", avatar(upload(owner, "AVATAR"))).andExpect(status().isOk());
        patchAs(owner, "/api/v1/plans/" + planId,
                "{\"coverMediaId\":\"" + upload(owner, "PLAN_COVER") + "\",\"version\":0}")
                .andExpect(status().isOk());
        String event = postAs(owner, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Boat\"}")
                .andReturn().getResponse().getContentAsString();
        postAs(owner, "/api/v1/events/" + JsonPath.read(event, "$.id") + "/photos",
                "{\"mediaId\":\"" + upload(owner, "EVENT_PHOTO") + "\"}").andExpect(status().isCreated());

        // Every reference to media must go through MediaLibrary.attach, or the cleanup job would delete it.
        Long unattachedReferences = jdbc.queryForObject("""
                SELECT count(*) FROM media_objects m WHERE m.attached_at IS NULL AND (
                    EXISTS (SELECT 1 FROM users u WHERE u.avatar_media_id = m.id)
                 OR EXISTS (SELECT 1 FROM plans p WHERE p.cover_media_id = m.id)
                 OR EXISTS (SELECT 1 FROM event_photos e WHERE e.media_id = m.id)
                 OR EXISTS (SELECT 1 FROM expenses x WHERE x.receipt_media_id = m.id)
                 OR EXISTS (SELECT 1 FROM settlements s WHERE s.proof_media_id = m.id)
                 OR EXISTS (SELECT 1 FROM chat_messages c WHERE c.media_id = m.id))""", Long.class);
        assertThat(unattachedReferences).isZero();
    }

    @Test
    void uploadRequestsAreValidated() throws Exception {
        TestUser user = newUser();
        expectFieldError(postAs(user, "/api/v1/media/uploads",
                "{\"kind\":\"AVATAR\",\"contentType\":\"image/gif\",\"sizeBytes\":10}"), "contentType");
        expectFieldError(postAs(user, "/api/v1/media/uploads",
                "{\"kind\":\"AVATAR\",\"contentType\":\"image/png\",\"sizeBytes\":0}"), "sizeBytes");
        expectFieldError(postAs(user, "/api/v1/media/uploads",
                "{\"kind\":\"AVATAR\",\"contentType\":\"image/png\",\"sizeBytes\":10485761}"), "sizeBytes");
        expectError(postAs(user, "/api/v1/media/uploads",
                "{\"kind\":\"VIDEO\",\"contentType\":\"image/png\",\"sizeBytes\":10}"), 400, "VALIDATION_FAILED");
    }

    @Test
    void uploadsAreRateLimitedPerUser() throws Exception {
        TestUser user = newUser();
        // Requests count even when their uploads are gone (released uploads cannot reset the limit).
        jdbc.update("""
                INSERT INTO media_upload_requests (owner_id, requested_at)
                SELECT ?, now() - interval '50 minutes' FROM generate_series(1, 60)""", user.id());

        postAs(user, "/api/v1/media/uploads", "{\"kind\":\"AVATAR\",\"contentType\":\"image/png\",\"sizeBytes\":10}")
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.code").value("RATE_LIMITED"))
                .andExpect(header().exists("Retry-After"));
        jdbc.update("UPDATE media_upload_requests SET requested_at = now() - interval '2 hours' WHERE owner_id = ?",
                user.id());
        postAs(user, "/api/v1/media/uploads", "{\"kind\":\"AVATAR\",\"contentType\":\"image/png\",\"sizeBytes\":10}")
                .andExpect(status().isCreated());
    }

    @Test
    void avatarsAttachOnceAndReplacedFilesAreDeleted() throws Exception {
        TestUser user = newUser();
        TestUser other = newUser();
        UUID pending = uploadOnly(user, "AVATAR", PNG);
        UUID photo = upload(user, "EVENT_PHOTO");
        UUID foreign = upload(other, "AVATAR");

        expectError(patchAs(user, "/api/v1/users/me", avatar(pending)), 422, "MEDIA_NOT_READY");
        expectError(patchAs(user, "/api/v1/users/me", avatar(photo)), 404, "MEDIA_NOT_FOUND");
        expectError(patchAs(user, "/api/v1/users/me", avatar(foreign)), 404, "MEDIA_NOT_FOUND");
        expectError(patchAs(user, "/api/v1/users/me", avatar(UUID.randomUUID())), 404, "MEDIA_NOT_FOUND");

        UUID first = upload(user, "AVATAR");
        patchAs(user, "/api/v1/users/me", avatar(first))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.avatarUrl").isNotEmpty());
        UUID planId = createPlan(user);
        getAs(user, "/api/v1/plans/" + planId + "/members")
                .andExpect(jsonPath("$[0].user.avatarUrl").isNotEmpty());
        // Same id again: nothing changes. Attached ids cannot be reused elsewhere.
        patchAs(user, "/api/v1/users/me", avatar(first)).andExpect(status().isOk());

        String firstKey = objectKey(first);
        UUID second = upload(user, "AVATAR");
        patchAs(user, "/api/v1/users/me", avatar(second)).andExpect(jsonPath("$.avatarUrl").isNotEmpty());
        assertThat(mediaRows(first)).isZero();
        assertThat(queued(firstKey)).isTrue();

        patchAs(user, "/api/v1/users/me", "{\"avatarMediaId\":null}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.avatarUrl").doesNotExist());
        assertThat(mediaRows(second)).isZero();

        cleanup.run();
        assertThat(queued(firstKey)).isFalse();
        assertThat(storage.head(firstKey)).isEmpty();
    }

    @Test
    void abandonedUploadsAreCleanedUp() throws Exception {
        TestUser user = newUser();
        UUID pending = uploadOnly(user, "CHAT_IMAGE", PNG);
        UUID unattached = upload(user, "CHAT_IMAGE");
        UUID fresh = upload(user, "CHAT_IMAGE");
        String pendingKey = objectKey(pending);
        jdbc.update("UPDATE media_objects SET created_at = now() - interval '2 days' WHERE id IN (?, ?)",
                pending, unattached);

        cleanup.run();

        assertThat(mediaRows(pending)).isZero();
        assertThat(mediaRows(unattached)).isZero();
        assertThat(mediaRows(fresh)).isOne();
        assertThat(storage.head(pendingKey)).isEmpty();
        assertThat(queued(pendingKey)).isFalse();
    }

    private static void put(URI url, byte[] bytes) throws Exception {
        HttpResponse<String> response = HTTP.send(HttpRequest.newBuilder(url).header("Content-Type", "image/png")
                .PUT(HttpRequest.BodyPublishers.ofByteArray(bytes)).build(), HttpResponse.BodyHandlers.ofString());
        assertThat(response.statusCode()).isEqualTo(200);
    }

    private static String avatar(UUID mediaId) {
        return "{\"avatarMediaId\":\"" + mediaId + "\"}";
    }

    private String objectKey(UUID mediaId) {
        return jdbc.queryForObject("SELECT object_key FROM media_objects WHERE id = ?", String.class, mediaId);
    }

    private long mediaRows(UUID mediaId) {
        return jdbc.queryForObject("SELECT count(*) FROM media_objects WHERE id = ?", Long.class, mediaId);
    }

    private boolean queued(String key) {
        return jdbc.queryForObject("SELECT count(*) FROM media_deletions WHERE object_key = ?", Long.class, key) > 0;
    }
}
