package com.planplaytogether.itinerary.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.ApiTestSupport;
import com.planplaytogether.plan.service.PlanPurgeService;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.web.servlet.ResultActions;

class EventPhotoControllerIT extends ApiTestSupport {

    @Autowired
    private PlanPurgeService purger;

    @Test
    void membersAddPhotosThatShowInTheEventDetail() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        UUID eventId = createEvent(owner, planId);
        UUID mediaId = upload(member, "EVENT_PHOTO");

        String photo = addPhoto(member, eventId, mediaId)
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").isNotEmpty())
                .andExpect(jsonPath("$.url").isNotEmpty())
                .andExpect(jsonPath("$.thumbUrl").doesNotExist())
                .andExpect(jsonPath("$.uploadedBy.id").value(member.id().toString()))
                .andExpect(jsonPath("$.createdAt").isNotEmpty())
                .andReturn().getResponse().getContentAsString();

        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.photoCount").value(1))
                .andExpect(jsonPath("$.photos", hasSize(1)))
                .andExpect(jsonPath("$.photos[0].id").value((String) JsonPath.read(photo, "$.id")))
                .andExpect(jsonPath("$.photos[0].url").isNotEmpty())
                .andExpect(jsonPath("$.version").value(0));
        getAs(owner, "/api/v1/plans/" + planId + "/itinerary").andExpect(jsonPath("$.ideas[0].photoCount").value(1));
        assertThat(jdbc.queryForObject("SELECT plan_id FROM media_objects WHERE id = ?", UUID.class, mediaId))
                .isEqualTo(planId);

        // An attached upload cannot be used twice.
        expectError(addPhoto(member, eventId, mediaId), 404, "MEDIA_NOT_FOUND");
    }

    @Test
    void onlyOwnReadyPhotoUploadsCanBeAdded() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        UUID eventId = createEvent(owner, planId);

        expectError(addPhoto(owner, eventId, upload(member, "EVENT_PHOTO")), 404, "MEDIA_NOT_FOUND");
        expectError(addPhoto(owner, eventId, upload(owner, "RECEIPT")), 404, "MEDIA_NOT_FOUND");
        expectError(addPhoto(owner, eventId, uploadOnly(owner, "EVENT_PHOTO", PNG)), 422, "MEDIA_NOT_READY");
        expectFieldError(postAs(owner, "/api/v1/events/" + eventId + "/photos", "{}"), "mediaId");
        expectError(addPhoto(outsider, eventId, upload(outsider, "EVENT_PHOTO")), 403, "NOT_PLAN_MEMBER");
        expectError(addPhoto(owner, UUID.randomUUID(), upload(owner, "EVENT_PHOTO")), 404, "EVENT_NOT_FOUND");
    }

    @Test
    void uploaderOrOwnerRemovesAPhotoAndItsFile() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        TestUser other = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        join(owner, planId, other);
        UUID eventId = createEvent(owner, planId);
        UUID mediaId = upload(member, "EVENT_PHOTO");
        String photoId = JsonPath.read(addPhoto(member, eventId, mediaId)
                .andReturn().getResponse().getContentAsString(), "$.id");
        String key = objectKey(mediaId);
        String url = "/api/v1/events/" + eventId + "/photos/" + photoId;

        expectError(deleteAs(outsider, url), 403, "NOT_PLAN_MEMBER");
        expectError(deleteAs(other, url), 403, "FORBIDDEN");
        deleteAs(owner, url).andExpect(status().isNoContent());
        expectError(deleteAs(owner, url), 404, "MEDIA_NOT_FOUND");

        getAs(member, "/api/v1/events/" + eventId).andExpect(jsonPath("$.photos", hasSize(0)));
        assertThat(queued(key)).isTrue();
    }

    @Test
    void deletingTheEventReleasesItsPhotos() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        UUID eventId = createEvent(owner, planId);
        UUID mediaId = upload(owner, "EVENT_PHOTO");
        addPhoto(owner, eventId, mediaId).andExpect(status().isCreated());
        String key = objectKey(mediaId);

        deleteAs(owner, "/api/v1/events/" + eventId)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.deletedPhotoCount").value(1));
        assertThat(jdbc.queryForObject("SELECT count(*) FROM media_objects WHERE id = ?", Long.class, mediaId))
                .isZero();
        assertThat(queued(key)).isTrue();
    }

    @Test
    void purgingAPlanQueuesItsFiles() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        UUID eventId = createEvent(owner, planId);
        UUID mediaId = upload(owner, "EVENT_PHOTO");
        addPhoto(owner, eventId, mediaId).andExpect(status().isCreated());
        String key = objectKey(mediaId);
        deletePlan(owner, planId, "Munich Weekend").andExpect(status().isOk());
        jdbc.update("UPDATE plans SET purge_after = now() - interval '1 second' WHERE id = ?", planId);

        purger.purgeDue();

        assertThat(jdbc.queryForObject("SELECT count(*) FROM media_objects WHERE id = ?", Long.class, mediaId))
                .isZero();
        assertThat(queued(key)).isTrue();
    }

    private ResultActions addPhoto(TestUser user, UUID eventId, UUID mediaId)
            throws Exception {
        return postAs(user, "/api/v1/events/" + eventId + "/photos", "{\"mediaId\":\"" + mediaId + "\"}");
    }

    private UUID createEvent(TestUser user, UUID planId) throws Exception {
        String body = postAs(user, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Boat trip\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return UUID.fromString(JsonPath.read(body, "$.id"));
    }

    private String objectKey(UUID mediaId) {
        return jdbc.queryForObject("SELECT object_key FROM media_objects WHERE id = ?", String.class, mediaId);
    }

    private boolean queued(String key) {
        return jdbc.queryForObject("SELECT count(*) FROM media_deletions WHERE object_key = ?", Long.class, key) > 0;
    }
}
