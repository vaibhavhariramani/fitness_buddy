/// A simple daily water target: 33 ml per kg of body weight, rounded to the
/// nearest glass (250 ml) and kept within 1.5–4 L so an unusual or missing
/// weight can't produce an unsafe number.
int dailyWaterGoalMl(double weightKg) =>
    ((weightKg * 33 / 250).round() * 250).clamp(1500, 4000);
