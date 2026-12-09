//go:build linux

package api

import (
	"context"
	"fmt"
	"log"
	"net"
	"net/http"
	"os/exec"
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


type routePath struct { device, gateway, source string }

func lookupRoute(ip net.IP, marked bool) (routePath, error) {
 family := "-4"
 if ip.To4() == nil { family = "-6" }
 args := []string{"-o", family, "route", "get", ip.String()}
 if marked { args = append(args, "mark", fmt.Sprintf("0x%x", WarpSocketMark)) }
 ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
 defer cancel()
 out, err := exec.CommandContext(ctx, "ip", args...).CombinedOutput()
 if err != nil { return routePath{}, fmt.Errorf("ip route lookup failed: %w: %s", err, strings.TrimSpace(string(out))) }
 fields := strings.Fields(string(out))
 var path routePath
 for i := 0; i+1 < len(fields); i++ {
  switch fields[i] {
  case "dev": path.device = fields[i+1]
  case "via": path.gateway = fields[i+1]
  case "src": path.source = fields[i+1]
  }
 }
 if path.device == "" { return routePath{}, fmt.Errorf("route lookup returned no output device: %s", strings.TrimSpace(string(out))) }
 return path, nil
}

func validateMarkedEgress(ip net.IP) (routePath, error) {
 if ip == nil || ip.IsUnspecified() { return routePath{}, fmt.Errorf("cannot validate egress for an unspecified destination") }
 marked, err := lookupRoute(ip, true)
 if err != nil { return routePath{}, fmt.Errorf("marked WAN route lookup failed: %w", err) }
 direct, err := lookupRoute(ip, false)
 if err != nil { return routePath{}, fmt.Errorf("direct WAN route lookup failed: %w", err) }
 if marked != direct {
  return routePath{}, fmt.Errorf("marked route differs from direct WAN route for %s: marked dev=%s via=%s src=%s, direct dev=%s via=%s src=%s", ip, marked.device, marked.gateway, marked.source, direct.device, direct.gateway, direct.source)
 }
 iface, err := net.InterfaceByName(marked.device)
 if err != nil { return routePath{}, fmt.Errorf("selected WAN interface %s does not exist: %w", marked.device, err) }
 if iface.Flags&net.FlagUp == 0 { return routePath{}, fmt.Errorf("selected WAN interface %s is down", marked.device) }
 return marked, nil
}

func bindSocketToDevice(raw syscall.RawConn, device string) error {
 var socketErr error
 if err := raw.Control(func(fd uintptr) {
  socketErr = unix.SetsockoptString(int(fd), unix.SOL_SOCKET, unix.SO_BINDTODEVICE, device)
  if socketErr != nil { return }
  var actual string
  actual, socketErr = unix.GetsockoptString(int(fd), unix.SOL_SOCKET, unix.SO_BINDTODEVICE)
  if socketErr == nil && actual != device { socketErr = fmt.Errorf("SO_BINDTODEVICE verification mismatch: expected %q, got %q", device, actual) }
 }); err != nil { return fmt.Errorf("access socket to bind WAN device %s: %w", device, err) }
 if socketErr != nil { return fmt.Errorf("bind and verify socket to WAN device %s: %w", device, socketErr) }
 return nil
}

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
	if host, _, err := net.SplitHostPort(address); err == nil {
		if ip := net.ParseIP(strings.Trim(host, "[]")); ip != nil && !ip.IsUnspecified() {
			path, err := validateMarkedEgress(ip)
			if err != nil { return fmt.Errorf("refusing %s connection outside expected direct WAN: %w", network, err) }
			if err := bindSocketToDevice(raw, path.device); err != nil { return fmt.Errorf("refusing %s connection: %w", network, err) }
		} else if ip == nil && host != "" {
			return fmt.Errorf("refusing %s connection with unresolved remote address %q", network, address)
		}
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

// monitorMarkedEgress watches the selected direct-WAN route for the lifetime
// of the QUIC socket. If the route changes or becomes unverifiable, closing the
// socket tears down QUIC so MaintainTunnel can reconnect using a fresh route.
func monitorMarkedEgress(ctx context.Context, endpoint *net.UDPAddr, conn *net.UDPConn) {
	if endpoint == nil || endpoint.IP == nil || conn == nil { return }
	expected, err := validateMarkedEgress(endpoint.IP)
	if err != nil { _ = conn.Close(); return }
	ticker := time.NewTicker(2 * time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if _, err := conn.SyscallConn(); err != nil { return }
			current, err := validateMarkedEgress(endpoint.IP)
			if err != nil || current != expected {
				log.Printf("WARP-MASQUE direct WAN changed or became invalid; closing QUIC socket (expected dev=%s via=%s src=%s, current=%+v, error=%v)", expected.device, expected.gateway, expected.source, current, err)
				_ = conn.Close()
				return
			}
		}
	}
}

// listenMarkedUDP creates the outer QUIC socket and verifies its mark before
// returning it to quic-go.
func listenMarkedUDP(ctx context.Context, endpoint *net.UDPAddr) (*net.UDPConn, error) {
	if endpoint == nil || endpoint.IP == nil {
		return nil, fmt.Errorf("MASQUE endpoint is missing; refusing an unmarked socket")
	}
	path, err := validateMarkedEgress(endpoint.IP)
	if err != nil {
		return nil, fmt.Errorf("refusing MASQUE UDP connection: expected direct WAN route is not verified: %w", err)
	}
	network := "udp4"
	localAddr := "0.0.0.0:0"
	if endpoint.IP.To4() == nil {
		network = "udp6"
		localAddr = "[::]:0"
	}
	lc := net.ListenConfig{Control: func(network, address string, raw syscall.RawConn) error {
		if err := markAndVerifySocket(network, address, raw); err != nil { return err }
		current, err := validateMarkedEgress(endpoint.IP)
		if err != nil { return err }
		if current.device != path.device { return fmt.Errorf("WAN interface changed during socket creation: %s -> %s", path.device, current.device) }
		return bindSocketToDevice(raw, current.device)
	}}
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
