/// The release version. The CLI, the helper protocol, setup, doctor, the formula test, and the
/// changelog all follow this value; scripts/smoke.py fails when one of them disagrees.
public enum Release {
    public static let version = "2.0.0"
}
