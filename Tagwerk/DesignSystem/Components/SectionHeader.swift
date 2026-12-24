import SwiftUI

/// Abschnittskopf (5.17) mit optionaler Summe rechts.
struct SectionHeader: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.twSection).foregroundStyle(Color.twTextPrimary)
            Spacer()
            if let trailing {
                Text(trailing).font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
            }
        }
        .textCase(nil)
    }
}

/// Leerer Zustand (5.17).
struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var usesTagwerkLogo = false
    var titleFont = Font.twSection
    var messageFont = Font.twMeta
    var actionTitle: String? = nil
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: TW.Space.s) {
            if usesTagwerkLogo {
                Sunrise()
            } else {
                Image(systemName: symbol)
                    .font(.system(size: TW.Size.emptyIcon))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.twTextSecondary)
            }
            Text(title).font(titleFont)
            Text(message).font(messageFont).foregroundStyle(Color.twTextSecondary).multilineTextAlignment(.center)
            if let actionTitle {
                Button(actionTitle, action: action).buttonStyle(.glass).padding(.top, TW.Space.xs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(TW.Space.xl)
    }
}
