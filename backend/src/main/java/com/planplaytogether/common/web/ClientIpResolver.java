package com.planplaytogether.common.web;

import jakarta.servlet.http.HttpServletRequest;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.Optional;
import java.util.regex.Pattern;
import org.springframework.security.web.util.matcher.IpAddressMatcher;
import org.springframework.stereotype.Component;

/**
 * The address a request came from, for per-IP limits. Without trusted proxies it is the connection's address. Behind
 * trusted proxies ({@link ClientIpProperties}) {@code X-Forwarded-For} is read from the right: every hop a trusted
 * proxy added is skipped, and the first address before them is the client's. Entries a client wrote itself (further
 * left) are never used, so the header can't be forged past the proxy. Only IP literals are parsed, so a hostname in
 * the header never causes a DNS lookup.
 */
@Component
public class ClientIpResolver {

    static final String FORWARDED_FOR = "X-Forwarded-For";
    /** An IPv4 literal: four decimal parts (each ≤ 255, checked below). */
    private static final Pattern IPV4 = Pattern.compile("\\d{1,3}(\\.\\d{1,3}){3}");
    /**
     * An IPv6 literal (possibly ending in IPv4 form). The first character must be a hex digit or ':' — only then does
     * {@code InetAddress} parse the text as a literal instead of looking it up.
     */
    private static final Pattern IPV6 = Pattern.compile("[0-9a-fA-F:][0-9a-fA-F:.]{1,44}");

    private final List<IpAddressMatcher> trustedProxies;

    public ClientIpResolver(ClientIpProperties properties) {
        // An invalid entry fails the start, naming it: a typo here would silently trust nobody (or everybody).
        this.trustedProxies = properties.trustedProxies().stream().map(entry -> {
            try {
                return new IpAddressMatcher(entry);
            } catch (IllegalArgumentException ex) {
                throw new IllegalStateException("ppt.http.trusted-proxies: not an address or CIDR range: " + entry, ex);
            }
        }).toList();
    }

    public InetAddress resolve(HttpServletRequest request) {
        InetAddress client = parse(request.getRemoteAddr())
                .orElseThrow(() -> new IllegalStateException("The servlet container gave no client address."));
        if (trustedProxies.isEmpty()) {
            return client;
        }
        List<String> hops = forwardedHops(request);
        Collections.reverse(hops);
        for (String hop : hops) {
            if (!isTrusted(client)) {
                break;
            }
            Optional<InetAddress> previous = parse(hop);
            if (previous.isEmpty()) {
                break;   // a hop we can't read: stop at the last address we know
            }
            client = previous.get();
        }
        return client;
    }

    private boolean isTrusted(InetAddress address) {
        String literal = address.getHostAddress();
        return trustedProxies.stream().anyMatch(matcher -> matcher.matches(literal));
    }

    private static List<String> forwardedHops(HttpServletRequest request) {
        List<String> hops = new ArrayList<>();
        var headers = request.getHeaders(FORWARDED_FOR);
        while (headers != null && headers.hasMoreElements()) {
            for (String hop : headers.nextElement().split(",")) {
                hops.add(hop.trim());
            }
        }
        return hops;
    }

    /** An IP literal, also "[v6]:port" or "v4:port"; empty for anything else. */
    static Optional<InetAddress> parse(String value) {
        if (value == null) {
            return Optional.empty();
        }
        String text = value.trim();
        if (text.startsWith("[")) {
            int end = text.indexOf(']');
            if (end < 0) {
                return Optional.empty();
            }
            text = text.substring(1, end);
        } else if (text.indexOf(':') == text.lastIndexOf(':') && text.indexOf(':') > 0 && text.contains(".")) {
            text = text.substring(0, text.indexOf(':'));   // IPv4 with a port
        }
        int zone = text.indexOf('%');
        if (zone >= 0 && text.contains(":")) {
            text = text.substring(0, zone);   // a link-local zone ("fe80::1%eth0"): the address is enough for limits
        }
        boolean literal = text.contains(":")
                ? IPV6.matcher(text).matches()
                : IPV4.matcher(text).matches() && Arrays.stream(text.split("\\.")).allMatch(part -> Integer.parseInt(part) <= 255);
        if (!literal) {
            return Optional.empty();   // never handed to InetAddress: a name would be looked up
        }
        try {
            return Optional.of(InetAddress.getByName(text));   // a literal: no lookup
        } catch (UnknownHostException ex) {
            return Optional.empty();
        }
    }
}
