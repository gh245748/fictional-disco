/// `net = correct - wrong / 4`.
double examNet(int correct, int wrong) => correct - wrong / 4;

/// Two decimals with a decimal comma: 72.25 -> "72,25", -1.5 -> "-1,50".
String formatNet(double net) {
  final s = net.toStringAsFixed(2);
  // A negative zero or a tiny negative that rounds to zero prints "0,00".
  final text = s == '-0.00' ? '0.00' : s;
  return text.replaceFirst('.', ',');
}
