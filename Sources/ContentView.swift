import SwiftUI

// MARK: - Color Extension

extension Color {
    /// Islamic Green - Primary brand color (#2D6A4F)
    static let mihrabGreen = Color(red: 0.176, green: 0.416, blue: 0.310)
}

// MARK: - Content View

struct ContentView: View {
    @State private var viewModel = MihrabViewModel()
    @State private var showSettingsSheet = false
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            // FIRST LAYER: Background that covers entire screen including notch
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
            
            // SECOND LAYER: Main content
            VStack(spacing: 0) {
                // Header section
                ZStack {
                    Color(.systemGroupedBackground)
                    
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Mihrab")
                                .font(.system(size: 20, weight: .bold, design: .default))
                                .foregroundColor(.primary)
                            
                            VStack(alignment: .leading, spacing: 1) {
                                Text(viewModel.userLocation)
                                    .font(.system(size: 13, weight: .regular, design: .default))
                                    .foregroundColor(.secondary)
                                
                                if !viewModel.islamicDate.isEmpty {
                                    Text(viewModel.islamicDate)
                                        .font(.system(size: 11, weight: .regular, design: .default))
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        
                        Spacer()
                        
                        // Settings Button
                        Button(action: { showSettingsSheet = true }) {
                            Image(systemName: "gear")
                                .font(.system(size: 16, weight: .regular))
                                .foregroundColor(.primary)
                                .frame(width: 40, height: 40)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .frame(height: 60)
                
                // Scrollable Content
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 20) {
                        // Next Prayer Card - Premium focal point
                        nextPrayerCard
                        
                        // Prayer Times List
                        prayerTimesCard
                        
                        // Qibla Compass
                        qiblaCard
                        
                        // Bottom spacing
                        Color.clear.frame(height: 16)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                }
                .background(Color(.systemGroupedBackground))
            }
        }
        .sheet(isPresented: $showSettingsSheet) {
            settingsSheet
        }
    }
    
    // MARK: - Next Prayer Card (Premium Focal Point)

    
    private var nextPrayerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Next Prayer")
                .font(.system(size: 13, weight: .semibold, design: .default))
                .tracking(0.5)
                .foregroundColor(.secondary)
                .textCase(.uppercase)
            
            VStack(alignment: .leading, spacing: 8) {
                // Prayer Name - Focal point
                Text(viewModel.nextPrayer?.name ?? "–")
                    .font(.system(size: 36, weight: .bold, design: .default))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                // Prayer Time
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Time")
                            .font(.system(size: 11, weight: .regular, design: .default))
                            .foregroundColor(.white.opacity(0.7))
                        
                        Text(viewModel.nextPrayer.map { viewModel.formattedTime($0.time) } ?? "–")
                            .font(.system(size: 24, weight: .semibold, design: .default))
                            .monospacedDigit()
                            .foregroundColor(.white)
                    }
                    
                    Spacer()
                    
                    // Current Time Reference
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Now")
                            .font(.system(size: 11, weight: .regular, design: .default))
                            .foregroundColor(.white.opacity(0.7))
                        
                        Text(viewModel.formattedTime(viewModel.currentTime))
                            .font(.system(size: 18, weight: .semibold, design: .default))
                            .monospacedDigit()
                            .foregroundColor(.white)
                    }
                }
            }
            .padding(16)
            .background(Color.mihrabGreen)
            .cornerRadius(16)
        }
    }
    
    // MARK: - Prayer Times Card
    
    private var prayerTimesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Prayer Times Today")
                .font(.system(size: 13, weight: .semibold, design: .default))
                .tracking(0.5)
                .foregroundColor(.secondary)
                .textCase(.uppercase)
            
            VStack(spacing: 0) {
                ForEach(Array(viewModel.prayerTimes.enumerated()), id: \.offset) { index, prayer in
                    prayerTimeRow(prayer: prayer)
                    
                    if index < viewModel.prayerTimes.count - 1 {
                        Divider()
                            .padding(.vertical, 0)
                    }
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .background(Color(.secondarySystemGroupedBackground))
            .cornerRadius(16)
        }
    }
    
    private func prayerTimeRow(prayer: MihrabViewModel.PrayerTime) -> some View {
        HStack(alignment: .center, spacing: 12) {
            // SF Symbol Icon
            Image(systemName: prayerIcon(for: prayer.name))
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.mihrabGreen)
                .frame(width: 24, alignment: .center)
            
            // Prayer Name
            Text(prayer.name)
                .font(.system(size: 16, weight: .regular, design: .default))
                .foregroundColor(.primary)
            
            Spacer()
            
            // Time
            Text(viewModel.formattedTime(prayer.time))
                .font(.system(size: 16, weight: .semibold, design: .default))
                .monospacedDigit()
                .foregroundColor(.primary)
        }
        .frame(height: 48)
    }
    
    private func prayerIcon(for prayerName: String) -> String {
        switch prayerName.lowercased() {
        case "fajr":
            return "moon.stars"
        case "sunrise":
            return "sunrise"
        case "dhuhr":
            return "sun.max"
        case "asr":
            return "sun.max.fill"
        case "maghrib":
            return "sunset"
        case "isha":
            return "moon"
        default:
            return "clock"
        }
    }
    
    // MARK: - Qibla Card
    
    private var qiblaCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Qibla Direction")
                .font(.system(size: 13, weight: .semibold, design: .default))
                .tracking(0.5)
                .foregroundColor(.secondary)
                .textCase(.uppercase)
            
            VStack(spacing: 0) {
                VStack(spacing: 24) {
                    // Compass Circle
                    ZStack {
                        Circle()
                            .stroke(Color.mihrabGreen.opacity(0.2), lineWidth: 2)
                        
                        Circle()
                            .stroke(Color.mihrabGreen.opacity(0.1), lineWidth: 1)
                            .padding(12)
                        
                        VStack(spacing: 8) {
                            Image(systemName: "location.north.line.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(.mihrabGreen)
                            
                            Text("North")
                                .font(.system(size: 12, weight: .semibold, design: .default))
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(height: 140)
                    
                    VStack(alignment: .center, spacing: 8) {
                        Text("Bearing: 55°NE")
                            .font(.system(size: 16, weight: .semibold, design: .default))
                            .foregroundColor(.primary)
                        
                        Text("Hold device upright and rotate to face the Qibla")
                            .font(.system(size: 13, weight: .regular, design: .default))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(20)
            }
            .background(Color(.secondarySystemGroupedBackground))
            .cornerRadius(16)
        }
    }
    
    private var settingsSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                Text("Prayer Calculation Methods")
                    .font(.system(size: 20, weight: .bold, design: .default))
                    .foregroundColor(.primary)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                
                Divider()
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(PrayerCalculationMethod.allCases) { method in
                            VStack(spacing: 0) {
                                Button(action: {
                                    viewModel.calculationMethod = method
                                    showSettingsSheet = false
                                }) {
                                    HStack(alignment: .center, spacing: 12) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(method.rawValue)
                                                .font(.system(size: 16, weight: .regular, design: .default))
                                                .foregroundColor(.primary)
                                        }
                                        
                                        Spacer()
                                        
                                        if viewModel.calculationMethod == method {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(.mihrabGreen)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 20)
                                }
                                
                                if method != PrayerCalculationMethod.allCases.last {
                                    Divider()
                                        .padding(.horizontal, 20)
                                }
                            }
                        }
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        showSettingsSheet = false
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.mihrabGreen)
                }
            }
        }
    }
}
