import Foundation

enum Config {
    /// Number of candidates shown on the identify screen.
    static let topMatches = 3
    /// Photos are downscaled to this longest edge before analysis.
    static let maxImageEdge = 1600
    /// Palm SDK license ("palm") for this app (ai.qazsmartvision.palmdemo, iOS).
    /// Development license, valid through 2027-12-31.
    static let license = "QSVL1.bGljZW5zZWU9UWF6U21hcnRWaXNpb24gUGFsbSBEZW1vCnByb2R1Y3Q9cGFsbQpwbGF0Zm9ybT1pb3MKYXBwPWFpLnFhenNtYXJ0dmlzaW9uLnBhbG1kZW1vCmV4cGlyZXM9MjAyNy0xMi0zMQo=.Oga+opI2jXA/6Ljy1U8XwWbrOugVrr/Hko/Uv9wojTMDc5gu5SC8yZTYnzFbojDr1cEmaXHHvwjNsw5fxFMDCw=="
}
