package com.planplaytogether.chat.service;

/** The posted message; {@code created} is false when the {@code clientMsgId} was already used (a resend). */
public record ChatPostResult(ChatMessageView message, boolean created) {
}
