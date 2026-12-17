/// For SwiftUI previews: every handle except `taken` is available.
struct PreviewProfileSetupRepository: ProfileSetupRepository {
    var profile = UserProfile(id: "preview-user", email: "anna@mail.com", profileComplete: false)

    func loadProfile() async throws(APIError) -> UserProfile { profile }

    func checkHandle(_ handle: String) async throws(APIError) -> HandleAvailability {
        HandleAvailability(handle: handle, available: handle != "taken")
    }

    func saveNames(handle: String, displayName: String) async throws(APIError) -> UserProfile {
        UserProfile(id: profile.id, handle: handle, displayName: displayName, profileComplete: true)
    }

    func setAvatar(mediaId: String) async throws(APIError) -> UserProfile {
        UserProfile(id: profile.id, handle: "anna_s", displayName: "Anna", profileComplete: true)
    }
}
