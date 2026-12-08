//go:build linux

package api

import (
	"context"
	"net"
	"syscall"
	"testing"

	"golang.org/x/sys/unix"
)

// This is an integration test against a real kernel UDP socket. It must run
// with CAP_NET_ADMIN (or CAP_NET_RAW on kernels that permit SO_MARK with it).
func TestMarkedUDPSocketHasExpectedMark(t *testing.T) {
	conn, err := listenMarkedUDP(context.Background(), &net.UDPAddr{IP: net.ParseIP("127.0.0.1")})
	if err != nil {
		t.Fatalf("could not create a MASQUE socket with SO_MARK=0x%x: %v", WarpSocketMark, err)
	}
	defer conn.Close()

	raw, err := conn.SyscallConn()
	if err != nil {
		t.Fatalf("get raw UDP socket: %v", err)
	}
	var actual int
	var socketErr error
	if err := raw.Control(func(fd uintptr) {
		actual, socketErr = unix.GetsockoptInt(int(fd), unix.SOL_SOCKET, unix.SO_MARK)
	}); err != nil {
		t.Fatalf("inspect real UDP socket: %v", err)
	}
	if socketErr != nil {
		t.Fatalf("read SO_MARK from real UDP socket: %v", socketErr)
	}
	if actual != WarpSocketMark {
		t.Fatalf("real UDP socket mark = 0x%x; want 0x%x", actual, WarpSocketMark)
	}
	_ = syscall.SOL_SOCKET // Keep the test's syscall dependency explicit for Linux socket semantics.
}
