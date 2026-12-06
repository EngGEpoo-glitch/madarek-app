class SubscriptionPackage {
  const SubscriptionPackage({
    required this.id,
    required this.name,
    required this.codeCount,
    required this.durationDays,
    required this.price,
  });

  final String id;
  final String name;
  final int codeCount;
  final int durationDays;
  final double price;
}
