import SwiftUI

struct Dashboard: View {
    @ObservedObject var model: Model
    @ObservedObject var icons: MenuApps
    let controls: () -> Void
    let settings: () -> Void
    let open: (MenuApp) -> Void
    @State private var query = ""
    @State private var hovered: String?

    private var matches: [MenuApp] {
        icons.apps.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Image(nsImage: MenuBar.icon())
                Text("Mira").font(.system(size: 17, weight: .bold, design: .rounded))
                Spacer()
                Button(action: controls) { Label("Controls", systemImage: "slider.horizontal.3") }
                Button(action: settings) { Image(systemName: "gearshape") }
                    .help("Menu Bar Settings")
                    .accessibilityLabel("Menu Bar Settings")
            }
            appMenus
            if #available(macOS 27, *), model.hasAccess {
                HStack {
                    Label(icons.grouping ? "Grouped in Mira" : "Visible in menu bar", systemImage: "menubar.rectangle")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(icons.grouping ? "Restore Icons" : "Group Icons…") {
                        icons.setGrouping(!icons.grouping)
                    }
                }
                .font(.callout)
            }
            Divider()
            StatsGrid()
        }
        .padding(16)
        .frame(width: 388)
    }

    @ViewBuilder private var appMenus: some View {
        if model.hasAccess {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find a menu bar app", text: $query)
                    .textFieldStyle(.plain)
                    .onSubmit { if let app = matches.first { open(app) } }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
                Button(action: icons.refresh) { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.plain).disabled(icons.scanning)
                    .help("Refresh apps").accessibilityLabel("Refresh apps")
            }
            .padding(8)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
            let results = matches
            if results.isEmpty {
                Text(icons.scanning ? "Looking for menu bar apps…" :
                     query.isEmpty ? "No third-party menu bar apps found." : "No matching apps.")
                    .foregroundStyle(.secondary).frame(height: 56)
            } else {
                let columns = results.count == 6 || results.count > 10 ? 6 : 5
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: columns), spacing: 6) {
                        ForEach(results) { app in
                            Button { open(app) } label: {
                                VStack(spacing: 4) {
                                    Image(nsImage: app.application?.icon ?? NSApp.applicationIconImage)
                                        .resizable().frame(width: 36, height: 36)
                                    Text(app.name).font(.caption).lineLimit(1).truncationMode(.tail)
                                }
                                .frame(maxWidth: .infinity).frame(height: 60).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).help(app.name)
                            .background(Color.primary.opacity(hovered == app.id ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 10))
                            .onHover { inside in hovered = inside ? app.id : nil }
                        }
                    }
                }
                .frame(height: CGFloat(min(3, (results.count + columns - 1) / columns) * 66 - 6))
            }
            if let message = icons.message {
                Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack {
                Text("Allow Accessibility to open other apps’ menus.").fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Allow…", action: model.askForAccess)
            }
        }
    }
}
