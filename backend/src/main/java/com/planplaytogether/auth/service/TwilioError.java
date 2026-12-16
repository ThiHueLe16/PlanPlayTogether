package com.planplaytogether.auth.service;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** The parts of a Twilio error body we use: its error code (e.g. 21211) and HTTP status. */
@JsonIgnoreProperties(ignoreUnknown = true)
record TwilioError(Integer code, Integer status) {
}
