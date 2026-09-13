from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class MatchContext:
    network_peer_active: bool
    public_matchmaking: bool = False
    experimental_private: bool = False
    all_participants_consented: bool = False


@dataclass(frozen=True, slots=True)
class SafetyDecision:
    allowed: bool
    reason: str


class SafetyGate:
    """Fail-closed control gate.

    Version 0.0.x deliberately refuses every networked match. Private-network support
    stays disabled until YOMI 1.10.x APIs can distinguish a consented experimental lobby
    from public or unconsented play using runtime evidence rather than a user checkbox.
    """

    NETWORK_CONTROL_COMPILED_IN = False

    @classmethod
    def evaluate(cls, context: MatchContext) -> SafetyDecision:
        if context.public_matchmaking:
            return SafetyDecision(False, "public matchmaking is never allowed")
        if context.network_peer_active:
            if not cls.NETWORK_CONTROL_COMPILED_IN:
                return SafetyDecision(False, "network control is disabled in this build")
            if not context.experimental_private or not context.all_participants_consented:
                return SafetyDecision(False, "private experimental consent could not be proven")
        return SafetyDecision(True, "local or offline context")
