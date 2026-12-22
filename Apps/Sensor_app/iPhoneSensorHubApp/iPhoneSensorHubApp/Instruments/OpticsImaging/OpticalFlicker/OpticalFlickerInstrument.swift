import Foundation
import SwiftUI

extension OpticalFlickerPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.opticalFlicker",
            title: "Optical Flicker & OLED PWM Meter",
            subtitle: "Rolling-shutter scanline FFT (100 Hz – 10 kHz) & IEEE 1789",
            symbol: "lightbulb.max",
            accentHex: 0xBD610A,
            category: .opticsImaging,
            tags: [.optics, .camera, .dsp],
            resources: [.camera],
            permissions: [.camera],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Exploits the CMOS rolling shutter at 1/4000s exposure to convert vertical scanlines into a high-speed 1D optical waveform, measuring LED/OLED PWM dimming frequency, modulation depth %, flicker index, and IEEE 1789 risk.",
            hardwareSource: "Rear CMOS Rolling Shutter (Y-Plane) | 240 fps Capture | vDSP FFT",
            usageTips: "Hold 5–15 cm in front of an LED bulb, monitor, or OLED phone screen. Calibrate Readout Time against a known 120 Hz mains bulb if needed."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(OpticalFlickerView(plugin: self, context: context, compact: compact))
    }
}
