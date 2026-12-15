import SwiftUI

struct PipelineProgressView: View {
    let currentStage: PipelineStage
    let progress: Double

    private var stages: [PipelineStage] {
        if currentStage == .extractingText || currentStage == .summarizing && !isMediaPath {
            return [.extractingText, .summarizing, .synthesizing]
        }
        return [.extractingAudio, .transcribing, .summarizing, .synthesizing]
    }

    private var isMediaPath: Bool {
        currentStage == .extractingAudio || currentStage == .transcribing
    }

    var body: some View {
        VStack(spacing: 36) {
            progressRing
            stageTimeline
            progressLabel
        }
        .frame(maxWidth: 560)
    }

    private var progressRing: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.06), lineWidth: 3)
                .frame(width: 88, height: 88)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    LinearGradient(
                        colors: [Color.accentColor, Color.accentColor.opacity(0.6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .frame(width: 88, height: 88)
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.3), value: progress)

            Image(systemName: currentStage.icon)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.white)
                .symbolEffect(.pulse, options: .repeating)
        }
    }

    private var stageTimeline: some View {
        HStack(spacing: 0) {
            ForEach(Array(stages.enumerated()), id: \.element.id) { index, stage in
                stageNode(stage, index: index)
                if index < stages.count - 1 {
                    connector(after: index)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func stageNode(_ stage: PipelineStage, index: Int) -> some View {
        let isComplete = currentStageIndex > index
        let isCurrent = stage == currentStage

        return VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(isComplete ? Color.green.opacity(0.15) : isCurrent ? Color.accentColor.opacity(0.15) : .white.opacity(0.04))
                    .frame(width: 38, height: 38)

                Circle()
                    .strokeBorder(
                        isComplete ? Color.green : isCurrent ? Color.accentColor : .white.opacity(0.15),
                        lineWidth: 1.5
                    )
                    .frame(width: 38, height: 38)

                if isComplete {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.green)
                } else {
                    Image(systemName: stage.icon)
                        .font(.system(size: 14))
                        .foregroundStyle(isCurrent ? Color.accentColor : .white.opacity(0.35))
                }
            }

            Text(shortName(stage))
                .font(.system(size: 10, weight: isCurrent || isComplete ? .medium : .regular))
                .foregroundStyle(isCurrent || isComplete ? .white.opacity(0.8) : .white.opacity(0.4))
        }
        .frame(maxWidth: .infinity)
    }

    private func connector(after index: Int) -> some View {
        let isComplete = currentStageIndex > index + 1
        let isActive = currentStageIndex == index + 1

        return Rectangle()
            .fill(isComplete ? Color.green.opacity(0.4) : isActive ? Color.accentColor.opacity(0.4) : .white.opacity(0.08))
            .frame(height: 1.5)
            .frame(maxWidth: 50)
    }

    private var progressLabel: some View {
        VStack(spacing: 4) {
            Text("\(Int(progress * 100))%")
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.6))

            Text(currentStage.title)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.4))
        }
    }

    private var currentStageIndex: Int {
        stages.firstIndex(of: currentStage) ?? 0
    }

    private func shortName(_ stage: PipelineStage) -> String {
        switch stage {
        case .extractingAudio: return "Extract"
        case .extractingText: return "Read"
        case .transcribing: return "Transcribe"
        case .summarizing: return "Summarize"
        case .synthesizing: return "Synthesize"
        default: return stage.title
        }
    }
}
