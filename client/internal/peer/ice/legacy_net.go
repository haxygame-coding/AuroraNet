package ice

import (
	"net"

	v3 "github.com/pion/transport/v3"
	"github.com/pion/transport/v4"

	"github.com/netbirdio/netbird/client/internal/stdnet"
)

// legacyNet adapts the client's transport/v4 stdnet.Net to the transport/v3
// interface that github.com/netbirdio/ice/v4 still expects in AgentConfig.
// Remove this shim once the ICE dependency moves to transport/v4.
type legacyNet struct {
	*stdnet.Net
}

var _ v3.Net = (*legacyNet)(nil)

func newLegacyNet(n *stdnet.Net) v3.Net {
	return &legacyNet{Net: n}
}

func (n *legacyNet) Interfaces() ([]*v3.Interface, error) {
	ifaces, err := n.Net.Interfaces()
	if err != nil {
		return nil, err
	}

	out := make([]*v3.Interface, 0, len(ifaces))
	for _, iface := range ifaces {
		out = append(out, toLegacyInterface(iface))
	}
	return out, nil
}

func (n *legacyNet) InterfaceByIndex(index int) (*v3.Interface, error) {
	iface, err := n.Net.InterfaceByIndex(index)
	if err != nil {
		return nil, err
	}
	return toLegacyInterface(iface), nil
}

func (n *legacyNet) InterfaceByName(name string) (*v3.Interface, error) {
	iface, err := n.Net.InterfaceByName(name)
	if err != nil {
		return nil, err
	}
	return toLegacyInterface(iface), nil
}

func toLegacyInterface(iface *transport.Interface) *v3.Interface {
	conv := v3.NewInterface(iface.Interface)
	if addrs, err := iface.Addrs(); err == nil {
		for _, addr := range addrs {
			conv.AddAddress(addr)
		}
	}
	return conv
}

func (n *legacyNet) ListenUDP(network string, lAddr *net.UDPAddr) (v3.UDPConn, error) {
	return n.Net.ListenUDP(network, lAddr)
}

func (n *legacyNet) ListenTCP(network string, lAddr *net.TCPAddr) (v3.TCPListener, error) {
	listener, err := n.Net.ListenTCP(network, lAddr)
	if err != nil {
		return nil, err
	}
	return &legacyTCPListener{TCPListener: listener}, nil
}

type legacyTCPListener struct {
	transport.TCPListener
}

func (l *legacyTCPListener) AcceptTCP() (v3.TCPConn, error) {
	conn, err := l.TCPListener.AcceptTCP()
	if err != nil {
		return nil, err
	}
	return conn, nil
}

func (n *legacyNet) DialUDP(network string, lAddr, rAddr *net.UDPAddr) (v3.UDPConn, error) {
	return n.Net.DialUDP(network, lAddr, rAddr)
}

func (n *legacyNet) DialTCP(network string, lAddr, rAddr *net.TCPAddr) (v3.TCPConn, error) {
	return n.Net.DialTCP(network, lAddr, rAddr)
}

func (n *legacyNet) CreateDialer(dialer *net.Dialer) v3.Dialer {
	return n.Net.CreateDialer(dialer)
}
