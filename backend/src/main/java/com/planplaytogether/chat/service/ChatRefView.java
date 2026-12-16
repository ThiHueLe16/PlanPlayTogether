package com.planplaytogether.chat.service;

import java.util.UUID;

/** {@code "ref": {"type": "EXPENSE", "id"}} of a SYSTEM message. */
public record ChatRefView(String type, UUID id) {
}
