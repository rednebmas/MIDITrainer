import SwiftUI

struct CardsWebSheet: View {
    let page: CardsDeckPage
    @StateObject private var browser: CardsWebPage
    @Environment(\.dismiss) private var dismiss

    init(page: CardsDeckPage, deck: CardsDeck) {
        self.page = page
        _browser = StateObject(wrappedValue: CardsWebPage(url: page.url(for: deck)))
    }

    var body: some View {
        NavigationStack {
            CardsWebView(webView: browser.webView)
                .overlay {
                    if browser.isLoading { ProgressView() }
                }
                .navigationTitle(page.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .presentationSizing(.page)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if browser.canGoBack {
                Button("Back", systemImage: "chevron.backward") { browser.goBack() }
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
        }
    }
}
