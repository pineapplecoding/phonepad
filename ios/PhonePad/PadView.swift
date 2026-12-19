import SwiftUI

extension Color {
    init(hex: UInt32, _ a: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: a)
    }
}

/// Landscape controller for iPhone and iPad: a floating stick anywhere on the left,
/// six arcade buttons on the right (X Y Z on top, A B C below).
struct PadView: View {
    @EnvironmentObject var link: PadLink
    var accent: Color { link.player == 2 ? Color(hex: 0x22E4FF) : Color(hex: 0xFF2E88) }

    var body: some View {
        GeometryReader { g in
            ZStack {
                RadialGradient(colors: [Color(hex: 0x24103F), Color(hex: 0x0A0614)], center: .top, startRadius: 0, endRadius: g.size.width * 0.8)
                    .ignoresSafeArea()
                VStack(spacing: 10) {
                    TopBar(accent: accent)
                    HStack(spacing: 14) {
                        Stick(accent: accent)
                        let b = min(g.size.height * 0.33, g.size.width * 0.15, 150)
                        VStack(alignment: .trailing, spacing: 14) {
                            HStack(spacing: 8) {
                                Chip(name: "l", text: "L")
                                Chip(name: "r", text: "R")
                                DashChip()
                            }
                            Arcade(size: b)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct TopBar: View {
    @EnvironmentObject var link: PadLink
    let accent: Color
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach([1, 2], id: \.self) { p in
                    Button { link.player = p } label: {
                        Text("P\(p)").font(.system(size: 15, weight: .heavy, design: .rounded))
                            .frame(width: 46, height: 30)
                            .foregroundStyle(link.player == p ? Color(hex: 0x0A0614) : .white.opacity(0.7))
                            .background(link.player == p ? (p == 2 ? Color(hex: 0x22E4FF) : Color(hex: 0xFF2E88)) : .clear)
                    }
                }
            }
            .clipShape(Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.2), lineWidth: 1))
            Circle().fill(link.linked ? Color(hex: 0x6DFF7A) : Color(hex: 0xFFD23A)).frame(width: 8, height: 8)
                .shadow(color: link.linked ? Color(hex: 0x6DFF7A) : .clear, radius: 4)
            Text(link.status).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            Spacer(minLength: 8)
            Chip(name: "select", text: "SELECT")
            Chip(name: "start", text: "START")
        }
    }
}

/// Press-and-hold: down on touch, up on release, so holding a button holds it in the game.
struct Hold<Content: View>: View {
    @EnvironmentObject var link: PadLink
    let name: String
    @ViewBuilder let content: (Bool) -> Content
    @State private var down = false
    var body: some View {
        content(down)
            .scaleEffect(down ? 0.9 : 1)
            .brightness(down ? 0.12 : 0)
            .animation(.easeOut(duration: 0.06), value: down)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !down { down = true; link.set(name, true); UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                }
                .onEnded { _ in down = false; link.set(name, false) })
    }
}

struct Chip: View {
    let name: String, text: String
    var hot = false
    var body: some View {
        Hold(name: name) { _ in
            Text(text).font(.system(size: 13, weight: .bold, design: .rounded)).kerning(1)
                .padding(.horizontal, 15).padding(.vertical, 10)
                .foregroundStyle(.white)
                .background(hot ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFF4FA0), Color(hex: 0xB3125E)], startPoint: .top, endPoint: .bottom))
                                : AnyShapeStyle(.ultraThinMaterial))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.2), lineWidth: 1))
                .shadow(color: hot ? Color(hex: 0xFF2E88, 0.45) : .clear, radius: 10)
        }
    }
}

/// Not a button of its own: it double-taps the stick's direction (see PadLink.dash).
struct DashChip: View {
    @EnvironmentObject var link: PadLink
    @State private var down = false
    var body: some View {
        Text("DASH").font(.system(size: 13, weight: .bold, design: .rounded)).kerning(1)
            .padding(.horizontal, 15).padding(.vertical, 10)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [Color(hex: 0x3BE0A0), Color(hex: 0x12865A)], startPoint: .top, endPoint: .bottom))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.2), lineWidth: 1))
            .scaleEffect(down ? 0.9 : 1)
            .animation(.easeOut(duration: 0.06), value: down)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !down { down = true; link.dash(); UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
                .onEnded { _ in down = false })
    }
}

struct FaceButton: View {
    let name: String, word: String, sub: String
    let c1: UInt32, c2: UInt32
    let size: CGFloat
    var body: some View {
        Hold(name: name) { _ in
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(hex: c1), Color(hex: c2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().fill(RadialGradient(colors: [.white.opacity(0.34), .clear], center: UnitPoint(x: 0.3, y: 0.18), startRadius: 0, endRadius: size * 0.5))
                Circle().stroke(.white.opacity(0.22), lineWidth: 1.5)
                VStack(spacing: 3) {
                    Text(word).font(.system(size: size * (word.count == 1 ? 0.4 : 0.17), weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                    if !sub.isEmpty { Text(sub.uppercased()).font(.system(size: size * 0.1, weight: .bold)).kerning(2).opacity(0.8) }
                }
                .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            .shadow(color: Color(hex: c1, 0.45), radius: 14)
            .shadow(color: .black.opacity(0.45), radius: 10, y: 8)
        }
    }
}

/// Six buttons laid out like an arcade stick: two rows of three, each column a little higher than the last.
struct Arcade: View {
    let size: CGFloat
    var body: some View {
        let gap = size * 0.12
        HStack(alignment: .top, spacing: gap) {
            VStack(spacing: gap) {
                FaceButton(name: "x", word: "X", sub: "", c1: 0x3AA0FF, c2: 0x1546B8, size: size)
                FaceButton(name: "a", word: "A", sub: "", c1: 0xFFB23A, c2: 0xD0661A, size: size)
            }.offset(y: size * 0.22)
            VStack(spacing: gap) {
                FaceButton(name: "y", word: "Y", sub: "", c1: 0x7A5CFF, c2: 0x3B23B8, size: size)
                FaceButton(name: "b", word: "B", sub: "", c1: 0xFF6A3D, c2: 0xC2201E, size: size)
            }.offset(y: size * 0.06)
            VStack(spacing: gap) {
                FaceButton(name: "z", word: "Z", sub: "", c1: 0xFF4FA0, c2: 0xB3125E, size: size)
                FaceButton(name: "c", word: "C", sub: "", c1: 0x3BE0A0, c2: 0x12865A, size: size)
            }
        }
        .padding(.bottom, size * 0.22)
    }
}

/// Floating stick: wherever the thumb lands is the centre.
struct Stick: View {
    @EnvironmentObject var link: PadLink
    let accent: Color
    @State private var origin: CGPoint?
    @State private var knob: CGPoint = .zero
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26).fill(.white.opacity(0.025))
                .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.06), lineWidth: 1))
            if let o = origin {
                Circle().fill(.white.opacity(0.03)).overlay(Circle().stroke(accent.opacity(0.4), lineWidth: 1.5))
                    .frame(width: 160, height: 160).position(o).shadow(color: accent.opacity(0.35), radius: 20)
                Circle().fill(RadialGradient(colors: [.white.opacity(0.75), accent], center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: 40))
                    .frame(width: 74, height: 74).position(knob).shadow(color: accent, radius: 14)
            } else {
                VStack { Spacer(); Text("DRAG ANYWHERE HERE TO MOVE").font(.system(size: 11, weight: .semibold)).kerning(1.5).foregroundStyle(.white.opacity(0.3)).padding(.bottom, 12) }
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let o = origin ?? v.startLocation
                if origin == nil { origin = o }
                var dx = v.location.x - o.x, dy = v.location.y - o.y
                let d = (dx * dx + dy * dy).squareRoot(), m: CGFloat = 60
                if d > m { dx *= m / d; dy *= m / d }
                knob = CGPoint(x: o.x + dx, y: o.y + dy)
                link.setDirections(left: dx < -18, right: dx > 18, up: dy < -26, down: dy > 26)
            }
            .onEnded { _ in origin = nil; link.setDirections(left: false, right: false, up: false, down: false) })
    }
}
