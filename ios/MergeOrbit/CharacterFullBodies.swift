import SwiftUI

struct GuestFullBody: View {
    let guest: Guest

    var body: some View {
        Image("guest-\(guest.id)")
            .resizable().scaledToFit()
            .accessibilityLabel(Text(guest.name))
    }
}
