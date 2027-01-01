import CoreGraphics
import CoreTransferable
import DispliniKit
import SwiftUI
import UniformTypeIdentifiers

/// Shows the page before it is shared, so that nobody gives away more than they know.
struct CycleReportView: View {
    let logs: [CycleLog]
    let today: DayKey
    @State private var pdf: Data?
    @State private var picture: CGImage?

    var body: some View {
        CardForm {
            Section {
                if let pdf {
                    ShareLink(
                        item: CycleReportFile(data: pdf),
                        preview: SharePreview("Cycle overview")
                    ) { Label("Share or Print", systemImage: "square.and.arrow.up") }
                    .tint(.primary)
                }
            } footer: {
                Text("A PDF of the last 12 months, made on your device. Your notes and moods are not in it. It is only sent if you share it, and it isn't locked with a password.")
            }
            Section {
                if let picture {
                    Image(decorative: picture, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .accessibilityElement()
                        .accessibilityLabel("The page for your doctor")
                        .accessibilityIdentifier("cycleReport")
                }
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("For your doctor")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            let page = CycleReportPage(
                summary: CycleSummary(logs: logs, today: today), patterns: CyclePattern.find(in: logs)
            )
            let renderer = ImageRenderer(content: page.environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .large))
            renderer.scale = 2
            picture = renderer.cgImage
            pdf = Self.pdf(renderer)
        }
    }

    private static func pdf(_ renderer: ImageRenderer<some View>) -> Data? {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: CycleReportPage.size)
        guard let consumer = CGDataConsumer(data: data as CFMutableData), let file = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            return nil
        }
        renderer.render { _, draw in
            file.beginPDFPage(nil)
            draw(file)
            file.endPDFPage()
        }
        file.closePDF()
        return data as Data
    }
}

private struct CycleReportFile: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }
            .suggestedFileName("Cycle overview.pdf")
    }
}

/// One A4 page in points. The sizes are fixed, because it is paper and not a screen.
private struct CycleReportPage: View {
    static let size = CGSize(width: 595, height: 842)
    /// As many as fit on the page. Someone with very short cycles loses the oldest ones.
    private static let mostRows = 18

    let summary: CycleSummary
    let patterns: [CyclePattern]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Cycle overview").font(.system(size: 20, weight: .bold))
                Text("\(date(summary.from)) – \(date(summary.until))").font(.system(size: 11))
                Text("Written down by the person themselves in the app Displini. This is not a diagnosis.")
                    .font(.system(size: 9)).foregroundStyle(.gray)
            }
            heading("Periods")
            if summary.rows.isEmpty {
                Text("None logged.")
            } else {
                periods
            }
            heading("Symptoms")
            if summary.symptoms.isEmpty {
                Text("None logged.")
            } else {
                symptoms
            }
            Spacer(minLength: 0)
            Text("Cycle: days from the first day of this period to the first day of the next. A day counts as a period when light, medium or heavy bleeding was logged. Periods that weren't logged make a cycle look longer. A dash means it is not known.")
                .font(.system(size: 8)).foregroundStyle(.gray)
        }
        .font(.system(size: 10))
        .foregroundStyle(.black)
        .padding(40)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(.white)
    }

    private var periods: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
            GridRow {
                Text("First day")
                Text("Period")
                Text("Cycle")
                Text("Heaviest bleeding")
                Text("Heavy days")
                Text("Spotting days")
            }
            .fontWeight(.semibold)
            Divider()
            ForEach(summary.rows.prefix(Self.mostRows), id: \.self) { row in
                GridRow {
                    Text(date(row.start))
                    Text(days(row.length))
                    Text(days(row.cycle))
                    Text(row.heaviest.title)
                    Text(row.heavyDays, format: .number)
                    Text(row.spottingDays, format: .number)
                }
            }
        }
    }

    private var symptoms: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
            GridRow {
                Text("Symptom")
                Text("Days")
                Text("Severe days")
                Text("Worst")
                Text("Usually")
            }
            .fontWeight(.semibold)
            Divider()
            ForEach(summary.symptoms, id: \.self) { symptom in
                GridRow {
                    Text(CycleSymptom.name(of: symptom.id))
                    Text(symptom.days, format: .number)
                    Text(symptom.severeDays, format: .number)
                    Text(symptom.worst?.title ?? "–")
                    Text(patterns.first { $0.symptom == symptom.id }?.text ?? "–")
                }
            }
        }
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold))
    }

    private func date(_ day: DayKey) -> String { day.date().formatted(date: .abbreviated, time: .omitted) }

    private func days(_ count: Int?) -> String { count.map { String(localized: "\($0) days") } ?? "–" }
}
