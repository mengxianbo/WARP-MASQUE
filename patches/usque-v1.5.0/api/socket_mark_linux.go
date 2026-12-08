//go:build linux

package api

import (
	"context"
	"fmt"
	"net"
	"syscall"

	"golang.org/x/sys/unix"
)

// WarpSocketMark matches the dedicated OpenRung production traffic mark.
// It is applied to the MASQUE outer UDP socket before QUIC can send packets.
const WarpSocketMark = 0x4f52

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

	lc := net.ListenConfig{
		Control: func(network, address string, raw syscall.RawConn) error {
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
				return fmt.Errorf("access MASQUE UDP socket for SO_MARK: %w", err)
			}
			if socketErr != nil {
				return fmt.Errorf("apply and verify MASQUE SO_MARK=0x%x: %w", WarpSocketMark, socketErr)
			}
			return nil
		},
	}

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
