#if canImport(CellUseTunnel)
import CellUseTunnel

/// El camino que da la vuelta dentro del mismo teléfono. Lo hace CellUseTunnel: solo lleva lo de 10.7.0.1 y nada más.
final class PacketTunnelProvider: CellUsePacketTunnelProvider, @unchecked Sendable {}
#endif
