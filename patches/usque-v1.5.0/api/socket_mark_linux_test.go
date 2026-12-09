//go:build linux

package api

import (
	"context"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"syscall"
	"testing"

	"golang.org/x/sys/unix"
)

// These integration tests inspect SO_MARK on real kernel sockets. They must
// run with CAP_NET_ADMIN (or CAP_NET_RAW on kernels that permit SO_MARK with it).
func assertRealSocketMark(t *testing.T, conn net.Conn) {
	t.Helper()
	raw, ok := conn.(syscallConn)
	if !ok {
		t.Fatalf("connection %T does not expose SyscallConn", conn)
	}
	sc, err := raw.SyscallConn()
	if err != nil {
		t.Fatalf("get raw socket: %v", err)
	}
	var actual int
	var socketErr error
	if err := sc.Control(func(fd uintptr) {
		actual, socketErr = unix.GetsockoptInt(int(fd), unix.SOL_SOCKET, unix.SO_MARK)
	}); err != nil {
		t.Fatalf("inspect real socket: %v", err)
	}
	if socketErr != nil {
		t.Fatalf("read SO_MARK from real socket: %v", socketErr)
	}
	if actual != WarpSocketMark {
		t.Fatalf("real socket mark = 0x%x; want 0x%x", actual, WarpSocketMark)
	}
	var boundDevice string
	if err := sc.Control(func(fd uintptr) {
		boundDevice, socketErr = unix.GetsockoptString(int(fd), unix.SOL_SOCKET, unix.SO_BINDTODEVICE)
	}); err != nil { t.Fatalf("inspect SO_BINDTODEVICE: %v", err) }
	if socketErr != nil { t.Fatalf("read SO_BINDTODEVICE: %v", socketErr) }
	if boundDevice != "lo" { t.Fatalf("real socket bound device = %q; want lo", boundDevice) }
}

type syscallConn interface {
	SyscallConn() (syscall.RawConn, error)
}

func TestMarkedUDPSocketHasExpectedMark(t *testing.T) {
	conn, err := listenMarkedUDP(context.Background(), &net.UDPAddr{IP: net.ParseIP("127.0.0.1")})
	if err != nil {
		t.Fatalf("could not create MASQUE UDP socket with SO_MARK=0x%x: %v", WarpSocketMark, err)
	}
	defer conn.Close()
	assertRealSocketMark(t, conn)
}

func TestMarkedTCPSocketHasExpectedMark(t *testing.T) {
	listener, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	accepted := make(chan net.Conn, 1)
	go func() {
		conn, acceptErr := listener.Accept()
		if acceptErr == nil {
			accepted <- conn
		}
	}()
	conn, err := newMarkedDialer(nil).DialContext(context.Background(), "tcp4", listener.Addr().String())
	if err != nil {
		t.Fatalf("create marked TCP connection: %v", err)
	}
	defer conn.Close()
	assertRealSocketMark(t, conn)
	select {
	case peer := <-accepted:
		_ = peer.Close()
	default:
	}
}

func TestMarkedBootstrapDNSSocketHasExpectedMark(t *testing.T) {
	listener, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	_, portText, err := net.SplitHostPort(listener.LocalAddr().String())
	if err != nil {
		t.Fatal(err)
	}
	port, err := strconv.Atoi(portText)
	if err != nil {
		t.Fatal(err)
	}
	resolver, err := newMarkedResolverAtPort([]string{"127.0.0.1"}, strconv.Itoa(port))
	if err != nil {
		t.Fatalf("create marked bootstrap resolver: %v", err)
	}
	conn, err := resolver.Dial(context.Background(), "udp", listener.LocalAddr().String())
	if err != nil {
		t.Fatalf("create marked bootstrap DNS socket: %v", err)
	}
	defer conn.Close()
	assertRealSocketMark(t, conn)
}

func TestMarkedEgressRejectsDifferentWANPath(t *testing.T) {
 dir := t.TempDir()
 ipcmd := filepath.Join(dir, "ip")
 script := "#!/bin/sh\ncase \" $* \" in *\" mark 0x4f52 \"*) echo '203.0.113.9 dev lo src 127.0.0.1' ;; *) echo '203.0.113.9 via 192.0.2.1 dev lo src 127.0.0.2' ;; esac\n"
 if err := os.WriteFile(ipcmd, []byte(script), 0755); err != nil { t.Fatal(err) }
 t.Setenv("PATH", dir)
 _, err := validateMarkedEgress(net.ParseIP("203.0.113.9"))
 if err == nil { t.Fatal("expected marked route mismatch to fail closed") }
}

func TestMarkedEgressAcceptsSameDirectWANPath(t *testing.T) {
 dir := t.TempDir()
 ipcmd := filepath.Join(dir, "ip")
 script := "#!/bin/sh\necho '203.0.113.9 dev lo src 127.0.0.1'\n"
 if err := os.WriteFile(ipcmd, []byte(script), 0755); err != nil { t.Fatal(err) }
 t.Setenv("PATH", dir)
 if _, err := validateMarkedEgress(net.ParseIP("203.0.113.9")); err != nil { t.Fatalf("same direct WAN path rejected: %v", err) }
}


func TestMarkedUDPSocketIPv6HasExpectedMark(t *testing.T) {
	conn, err := listenMarkedUDP(context.Background(), &net.UDPAddr{IP: net.ParseIP("::1")})
	if err != nil {
		t.Fatalf("could not create IPv6 MASQUE UDP socket with SO_MARK=0x%x: %v", WarpSocketMark, err)
	}
	defer conn.Close()
	assertRealSocketMark(t, conn)
}

func TestMarkedBootstrapDNSIPv6SocketHasExpectedMark(t *testing.T) {
	listener, err := net.ListenPacket("udp6", "[::1]:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	_, portText, err := net.SplitHostPort(listener.LocalAddr().String())
	if err != nil {
		t.Fatal(err)
	}
	resolver, err := newMarkedResolverAtPort([]string{"::1"}, portText)
	if err != nil {
		t.Fatalf("create IPv6 marked bootstrap resolver: %v", err)
	}
	conn, err := resolver.Dial(context.Background(), "udp6", listener.LocalAddr().String())
	if err != nil {
		t.Fatalf("create marked IPv6 bootstrap DNS socket: %v", err)
	}
	defer conn.Close()
	assertRealSocketMark(t, conn)
}

func TestMarkedEgressIPv6RejectsDifferentPolicyRoute(t *testing.T) {
	dir := t.TempDir()
	ipcmd := filepath.Join(dir, "ip")
	script := "#!/bin/sh\ncase \" $* \" in *\" -6 route get \"*) ;; *) echo 'IPv6 route lookup did not use -6' >&2; exit 2 ;; esac\ncase \" $* \" in *\" mark 0x4f52 \"*) echo '2001:db8::9 dev lo src ::1' ;; *) echo '2001:db8::9 via fe80::1 dev lo src ::1' ;; esac\n"
	if err := os.WriteFile(ipcmd, []byte(script), 0755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)
	_, err := validateMarkedEgress(net.ParseIP("2001:db8::9"))
	if err == nil {
		t.Fatal("expected IPv6 marked-policy route mismatch to fail closed")
	}
}

func TestMarkedEgressIPv6AcceptsSameDirectPolicyRoute(t *testing.T) {
	dir := t.TempDir()
	ipcmd := filepath.Join(dir, "ip")
	script := "#!/bin/sh\ncase \" $* \" in *\" -6 route get \"*) echo '2001:db8::9 dev lo src ::1' ;; *) echo 'IPv6 route lookup did not use -6' >&2; exit 2 ;; esac\n"
	if err := os.WriteFile(ipcmd, []byte(script), 0755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)
	if _, err := validateMarkedEgress(net.ParseIP("2001:db8::9")); err != nil {
		t.Fatalf("same IPv6 direct WAN path rejected: %v", err)
	}
}


func TestMarkedIPv6TCPSocketHasExpectedMark(t *testing.T) {
	listener, err := net.Listen("tcp6", "[::1]:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	accepted := make(chan net.Conn, 1)
	go func() {
		conn, acceptErr := listener.Accept()
		if acceptErr == nil {
			accepted <- conn
		}
	}()
	conn, err := newMarkedDialer(nil).DialContext(context.Background(), "tcp6", listener.Addr().String())
	if err != nil {
		t.Fatalf("create marked IPv6 TCP connection: %v", err)
	}
	defer conn.Close()
	assertRealSocketMark(t, conn)
	select {
	case peer := <-accepted:
		_ = peer.Close()
	default:
	}
}
