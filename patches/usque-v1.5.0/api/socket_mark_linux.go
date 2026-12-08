//go:build linux

package api

import (
	"context"
	"fmt"
	"net"
	"net/http"
	"os"
	"strings"
	"sync/atomic"
	"syscall"
	"time"

	"golang.org/x/sys/unix"
)

// WarpSocketMark is the dedicated mark shared with OpenRung's production
// isolation rules. Every outer TCP, UDP and bootstrap-DNS socket must carry it.
const WarpSocketMark = 0x4f52

const bootstrapDNSEnv = "WARP_MASQUE_BOOTSTRAP_DNS"

// markAndVerifySocket applies SO_MARK before connect/bind and reads it back
// from the actual kernel socket. Returning an error prevents an unmarked
// connection from being used.
func markAndVerifySocket(network, address string, raw syscall.RawConn) error {
	var socketErr error
	if err := raw.Control(func(fd uintptr) {
		socketErr = unix.SetsockoptInt(int(fd), unix.SOL_SOCKET, unix.SO_MARK, WarpSocketMark)
		if socketErr != nil {
			return
		}
		var actual int
		actual, socketErr = unix.GetsockoptInt(int(fd), unix.SOL_SOCKET, unix.SO_MARK)
		if socketErr == nil && actual != WarpSocketMark {
			socketErr = fmt.Errorf("SO_MARK verification mismatch: expected 0x%x, got 0x%x", WarpSocketMark, actual)
		}
	}); err != nil {
		return fmt.Errorf("access %s socket %s for SO_MARK: %w", network, address, err)
	}
	if socketErr != nil {
		return fmt.Errorf("apply and verify SO_MARK=0x%x on %s socket %s: %w", WarpSocketMark, network, address, socketErr)
	}
	return nil
}

func newMarkedDialer(resolver *net.Resolver) *net.Dialer {
	return &net.Dialer{
		Timeout:  15 * time.Second,
		Resolver: resolver,
		Control:  markAndVerifySocket,
	}
}

// newMarkedResolver resolves only through explicitly supplied bootstrap DNS
// servers. It deliberately avoids the system dnsmasq stub: dnsmasq's upstream
// sockets would not inherit this process's SO_MARK.
func newMarkedResolver(servers []string) (*net.Resolver, error) {
	return newMarkedResolverAtPort(servers, "53")
}

func newMarkedResolverAtPort(servers []string, port string) (*net.Resolver, error) {
	if len(servers) == 0 {
		return nil, fmt.Errorf("no bootstrap DNS servers configured")
	}
	validated := make([]string, 0, len(servers))
	for _, server := range servers {
		ip := net.ParseIP(strings.TrimSpace(server))
		if ip == nil {
			return nil, fmt.Errorf("invalid bootstrap DNS server IP %q", server)
		}
		validated = append(validated, ip.String())
	}
	var next atomic.Uint32
	rawDialer := newMarkedDialer(nil)
	resolver := &net.Resolver{
		PreferGo:     true,
		StrictErrors: true,
		Dial: func(ctx context.Context, network, _ string) (net.Conn, error) {
			index := int(next.Add(1)-1) % len(validated)
			address := net.JoinHostPort(validated[index], port)
			return rawDialer.DialContext(ctx, network, address)
		},
	}
	return resolver, nil
}

func bootstrapDNSServersFromEnv() []string {
	value := strings.TrimSpace(os.Getenv(bootstrapDNSEnv))
	if value == "" {
		// Explicit direct bootstrap resolvers; never inherit OpenWrt's local
		// dnsmasq stub because its upstream sockets cannot inherit our mark.
		value = "1.1.1.1,8.8.8.8"
	}
	return strings.FieldsFunc(value, func(r rune) bool {
		return r == ',' || r == ';' || r == ' ' || r == '\n' || r == '\t'
	})
}

func newMarkedHTTPClient() (*http.Client, error) {
	resolver, err := newMarkedResolver(bootstrapDNSServersFromEnv())
	if err != nil {
		return nil, err
	}
	dialer := newMarkedDialer(resolver)
	transport := &http.Transport{
		Proxy:                 nil,
		DialContext:           dialer.DialContext,
		ForceAttemptHTTP2:     true,
		TLSHandshakeTimeout:   10 * time.Second,
		ResponseHeaderTimeout: 20 * time.Second,
		IdleConnTimeout:       30 * time.Second,
	}
	return &http.Client{Transport: transport, Timeout: 45 * time.Second}, nil
}

// listenMarkedUDP creates the outer QUIC socket and verifies its mark before
// returning it to quic-go.
func listenMarkedUDP(ctx context.Context, endpoint *net.UDPAddr) (*net.UDPConn, error) {
	if endpoint == nil || endpoint.IP == nil {
		return nil, fmt.Errorf("MASQUE endpoint is missing; refusing an unmarked socket")
	}
	network := "udp4"
	localAddr := "0.0.0.0:0"
	if endpoint.IP.To4() == nil {
		network = "udp6"
		localAddr = "[::]:0"
	}
	lc := net.ListenConfig{Control: markAndVerifySocket}
	packetConn, err := lc.ListenPacket(ctx, network, localAddr)
	if err != nil {
		return nil, fmt.Errorf("create marked MASQUE UDP socket: %w", err)
	}
	udpConn, ok := packetConn.(*net.UDPConn)
	if !ok {
		_ = packetConn.Close()
		return nil, fmt.Errorf("unexpected MASQUE socket type %T", packetConn)
	}
	return udpConn, nil
}
