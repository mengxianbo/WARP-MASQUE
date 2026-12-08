//go:build linux

package api

import (
	"context"
	"net"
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
