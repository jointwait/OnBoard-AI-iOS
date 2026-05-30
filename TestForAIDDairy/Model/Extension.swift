//
//  Extension.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 22.05.2026.
//

import Foundation


extension Date {
    /// Секунди, що минули від цього моменту до зараз (для логів).
    var secondsElapsed: String {
        String(format: "%.1f", -timeIntervalSinceNow)
    }
}

extension String {
    /// `true`, якщо у рядку є хоча б один символ із кирилиці (блоки Cyrillic + Cyrillic Supplement).
    var containsCyrillic: Bool {
        unicodeScalars.contains { scalar in
            (0x0400...0x04FF).contains(scalar.value) ||
            (0x0500...0x052F).contains(scalar.value)
        }
    }
}
