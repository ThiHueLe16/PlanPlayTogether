package com.planplaytogether.common.web;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.net.InetAddress;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;

class ClientIpResolverTest {

    private static MockHttpServletRequest from(String remote, String... forwardedFor) {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr(remote);
        for (String header : forwardedFor) {
            request.addHeader(ClientIpResolver.FORWARDED_FOR, header);
        }
        return request;
    }

    private static String resolve(List<String> trusted, MockHttpServletRequest request) {
        return new ClientIpResolver(new ClientIpProperties(trusted)).resolve(request).getHostAddress();
    }

    @Test
    void withoutTrustedProxiesTheHeaderIsIgnored() {
        assertThat(resolve(List.of(), from("198.51.100.7", "1.2.3.4"))).isEqualTo("198.51.100.7");
    }

    @Test
    void aTrustedProxyHandsOverTheAddressItSaw() {
        assertThat(resolve(List.of("10.0.0.0/8"), from("10.0.0.5", "198.51.100.7"))).isEqualTo("198.51.100.7");
    }

    @Test
    void whatTheClientWroteItselfIsNeverBelieved() {
        // The client sent "X-Forwarded-For: 6.6.6.6"; the proxy appended the real address.
        assertThat(resolve(List.of("10.0.0.0/8"), from("10.0.0.5", "6.6.6.6, 198.51.100.7"))).isEqualTo("198.51.100.7");
    }

    @Test
    void severalTrustedProxiesAreSkipped() {
        assertThat(resolve(List.of("10.0.0.0/8", "192.168.1.1"), from("10.0.0.5", "6.6.6.6", "198.51.100.7, 192.168.1.1")))
                .isEqualTo("198.51.100.7");
    }

    @Test
    void anUntrustedSenderIsTheClientEvenWithAHeader() {
        assertThat(resolve(List.of("10.0.0.0/8"), from("203.0.113.9", "198.51.100.7"))).isEqualTo("203.0.113.9");
    }

    @Test
    void anUnreadableHopStopsAtTheLastKnownAddress() {
        assertThat(resolve(List.of("10.0.0.0/8"), from("10.0.0.5", "evil.example.com"))).isEqualTo("10.0.0.5");
    }

    @Test
    void readsLiteralsWithPortsAndIpv6() {
        assertThat(ClientIpResolver.parse("198.51.100.7:5678")).map(a -> a.getHostAddress()).contains("198.51.100.7");
        assertThat(ClientIpResolver.parse("[2001:db8::1]:443")).isPresent();
        assertThat(ClientIpResolver.parse("2001:db8::1")).isPresent();
    }

    @Test
    void namesAndBadNumbersAreNotAddresses() {
        // None of these may reach InetAddress.getByName, which would look a name up.
        assertThat(ClientIpResolver.parse("example.com")).isEmpty();
        assertThat(ClientIpResolver.parse("ab.cd")).isEmpty();
        assertThat(ClientIpResolver.parse("999.1.1.1")).isEmpty();
        assertThat(ClientIpResolver.parse("1.2.3")).isEmpty();
        assertThat(ClientIpResolver.parse("")).isEmpty();
        assertThat(ClientIpResolver.parse(null)).isEmpty();
        // Not starting with a hex digit or ':' → InetAddress would resolve it as a name.
        assertThat(ClientIpResolver.parse(".:")).isEmpty();
        assertThat(ClientIpResolver.parse("..::")).isEmpty();
    }

    @Test
    void aLinkLocalZoneIsDropped() throws Exception {
        assertThat(ClientIpResolver.parse("fe80::1%eth0")).contains(InetAddress.getByName("fe80::1"));
    }

    @Test
    void aBadTrustedProxySettingStopsTheStart() {
        assertThatThrownBy(() -> new ClientIpResolver(new ClientIpProperties(List.of("10.0.0.0/99"))))
                .isInstanceOf(IllegalStateException.class).hasMessageContaining("10.0.0.0/99");
    }

    @Test
    void blankSettingsMeanNoProxy() {
        assertThat(new ClientIpProperties(List.of(" ", "")).trustedProxies()).isEmpty();
        assertThat(new ClientIpProperties(null).trustedProxies()).isEmpty();
    }
}
