package com.planplaytogether.common.web;

import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * {@code ppt.http.trusted-proxies}: the reverse proxies (addresses or CIDR ranges, IPv4 or IPv6) whose
 * {@code X-Forwarded-For} is believed. Empty (the default) = no proxy: the connection's address is the client's, and
 * the header is ignored, so nobody can pick their own address for the per-IP limits.
 */
@ConfigurationProperties("ppt.http")
public record ClientIpProperties(List<String> trustedProxies) {

    public ClientIpProperties {
        trustedProxies = trustedProxies == null
                ? List.of()
                : trustedProxies.stream().map(String::trim).filter(entry -> !entry.isEmpty()).toList();
    }
}
