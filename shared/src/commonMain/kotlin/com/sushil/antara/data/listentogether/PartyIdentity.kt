package com.sushil.antara.data.listentogether

/**
 * Who this install is, to one party server.
 *
 * The server matches a returning member on [deviceId], but since upstream 1.11.1
 * that is only half of the check: the join must also present the bearer token
 * issued to that membership. Both ids are server-scoped pseudonyms derived from
 * a secret held in secure storage, never raw account or install identifiers.
 */
data class PartyIdentity(
    /** A pseudonymous id for the person, stable on this server. */
    val userId: String,
    /** A pseudonymous id for this install, stable on this server. */
    val deviceId: String,
    val displayName: String,
    val avatarUrl: String? = null,
)

/** Turning what is known about the listener into a [PartyIdentity]. */
object PartyIdentityFactory {

    /**
     * Build the identity, or null when a stable secure pseudonym cannot be made.
     *
     * @param installId this install's raw local id; it is never sent directly
     * @param serverBase the canonical target server, which scopes both pseudonyms
     * @param pseudonymSecret the verified local derivation key
     * @param nickname what the listener chose to be called, possibly blank
     * @param accountName the signed-in account's name, if any
     * @param accountEmail the signed-in account's email, if any
     * @param accountAvatarUrl the signed-in account's photo, if any
     * @param accountId the stable account id used by upstream, when available
     * @param profileId the active profile id used by upstream, when available
     */
    fun resolve(
        installId: String,
        serverBase: String,
        pseudonymSecret: String?,
        nickname: String,
        accountName: String? = null,
        accountEmail: String? = null,
        accountAvatarUrl: String? = null,
        accountId: String? = null,
        profileId: String? = null,
    ): PartyIdentity? {
        val install = installId.trim()
        val secret = pseudonymSecret?.takeIf { it.isNotBlank() }
        if (install.isEmpty() || serverBase.isBlank() || secret == null) return null

        val chosen = nickname.trim()
            .ifEmpty { accountName?.trim().orEmpty() }
            .ifEmpty { accountEmail?.substringBefore('@')?.trim().orEmpty() }
            .ifEmpty { FALLBACK_NAME }
        return PartyIdentity(
            userId = PartyPseudonyms.derive(
                secret,
                serverBase,
                userSubject(accountEmail, accountName, install, accountId, profileId),
            ),
            deviceId = PartyPseudonyms.derive(secret, serverBase, "device:$install"),
            displayName = chosen.take(MAX_NAME_LENGTH),
            // JoinRequest.Validate refuses anything not prefixed http:// or
            // https://, and every other member's device hands this to an image loader.
            avatarUrl = accountAvatarUrl?.trim()
                ?.takeIf { it.startsWith("http://") || it.startsWith("https://") },
        )
    }

    /**
     * The account subject used by the upstream derivation. Signed-in callers can
     * supply the exact account/profile ids. Signed-out installs retain the port's
     * existing support and use their local install id as the subject; every form
     * is HMAC-derived and never crosses the wire directly.
     */
    internal fun userSubject(
        accountEmail: String?,
        accountName: String?,
        installId: String,
        accountId: String? = null,
        profileId: String? = null,
    ): String {
        val stableAccountId = accountId?.trim()?.takeIf { it.isNotEmpty() }
        if (stableAccountId != null) return "user:$stableAccountId:${profileId?.trim().orEmpty()}"
        val account = accountEmail?.trim()?.lowercase()?.takeIf { it.isNotEmpty() }
            ?: accountName?.trim()?.lowercase()?.takeIf { it.isNotEmpty() }
            ?: installId
        return "user:$account:"
    }

    const val FALLBACK_NAME = "Listener"
    const val MAX_NAME_LENGTH = 48
}
