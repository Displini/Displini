import SwiftUI

/// The terms of use, which are also the license agreement (EULA) for the App Store.
///
/// Apple wants certain points in an agreement of our own: https://www.apple.com/legal/internet-services/itunes/dev/minterms/
/// Keep those when changing this text, change the date under it, and put the same text in App Store Connect.
struct TermsView: View {
    var body: some View {
        CardForm {
            Section {
                Text("These terms are an agreement between you and Displini, not with Apple. We are responsible for the app and what is in it. By using Displini you agree to them.")
                Text("What happens with your data is on the privacy page.")
                NavigationLink("Privacy") { PrivacyView() }
            }
            Section("What you may do") {
                Text("You may use Displini for yourself on every Apple device you own or control, as the terms of the App Store allow. Family Sharing and volume purchasing are included. You can't pass this right on to someone else.")
                Text("You may not copy, sell or rent out the app, or take it apart, unless the law allows it.")
                Text("If you are under 16, ask a parent or guardian first.")
            }
            Section("What to watch out for") {
                Text("Displini helps you plan. It is not a medical device and gives no medical advice. Don't use the cycle page to prevent or plan a pregnancy.")
                Text("A reminder can come late or not at all, for example when your device is off or notifications are silenced. Don't rely on Displini alone for medication or anything else where a missed reminder is dangerous.")
                Text("The AI assistant and the events found in your email can be wrong. Check them before you add them.")
            }
            Section("What you enter") {
                Text("Your tasks, notes and photos stay yours. Only add what you are allowed to, and respect the privacy of other people.")
                Text("If you connect another service, such as your email or calendar, its own terms apply too.")
            }
            Section("Price") {
                Text("Displini is free now. If something paid is added, you see the price and the conditions first, and nothing is charged unless you choose it.")
            }
            Section("If something goes wrong") {
                Text("We look after the app and answer your questions. Apple doesn't have to give any maintenance or support for it.")
                Text("If Displini doesn't do what it should, you have the rights that the law in your country gives you. You can also tell Apple, which then refunds what you paid for the app, if you paid. As far as the law allows, Apple has no other warranty obligation.")
                Text("We, not Apple, deal with any claim about the app. That includes product liability, legal requirements, consumer protection, privacy, and claims that the app infringes someone's rights.")
                Text("As far as the law allows, we are not liable for damage that comes from relying only on a reminder, an estimate or an answer of the assistant. Nothing here limits our liability where the law doesn't allow that.")
            }
            Section("Other rules") {
                Text("You confirm that you are not in a country under an embargo of the United States or that it calls a supporter of terrorism, and that you are not on one of its lists of prohibited or restricted parties.")
                Text("Apple and its subsidiaries are third-party beneficiaries of these terms. Once you accept them, Apple may enforce them against you.")
                Text("You can stop at any time by deleting the app. If we change these terms in a way that matters to you, we tell you in the app first.")
                Text("Dutch law applies. If you live in another country, you keep the protection that its consumer law gives you, and you can go to a court there.")
            }
            Section {
                Text("Displini, Eindhoven, the Netherlands")
                Link("support@displini.com", destination: URL(string: "mailto:support@displini.com")!)
            } header: {
                Text("Questions and complaints")
            } footer: {
                Text("Last changed on 30 December 2026.")
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Terms of Use")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
