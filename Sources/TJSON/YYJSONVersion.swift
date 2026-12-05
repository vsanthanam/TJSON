/// The version of yyjson that this library is a port of.
public enum YYJSONVersion {

    /// The major version number.
    public static let major = 0

    /// The minor version number.
    public static let minor = 13

    /// The patch version number.
    public static let patch = 0

    /// The version as a single number, with the major, minor and patch numbers in its three lowest
    /// bytes: `0x000D00`.
    public static let hex: UInt32 = 0x000D00

    /// The version as a string: `"0.13.0"`.
    public static let string = "0.13.0"
}
