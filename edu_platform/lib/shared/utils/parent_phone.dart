/// The number WhatsApp needs for a stored parent phone, or null when the stored
/// value is missing or is not a number we can message.
///
/// Egyptian mobile numbers are stored the local way ("01012345678"). WhatsApp
/// wants the full international form, with no plus and no leading zero
/// ("201012345678"), so a local number is moved to Egypt's country code and a
/// number that is already international is kept as it is. Anything else that
/// does not look like a full international number is rejected instead of being
/// turned into a link that opens a stranger's chat.
String? normalizeParentPhone(String? raw) {
  if (raw == null) return null;
  var digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.isEmpty) return null;

  // "00" is how a lot of people write an international prefix.
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('+')) digits = digits.substring(1);
  if (digits.contains('+')) return null;
  if (!RegExp(r'^[0-9]+$').hasMatch(digits)) return null;

  // A local Egyptian mobile: 01 followed by nine digits.
  if (digits.startsWith('0')) {
    if (digits.length == 11 && digits.startsWith('01')) {
      return '20${digits.substring(1)}';
    }
    return null;
  }

  // A local Egyptian mobile written without its leading zero.
  if (digits.length == 10 && digits.startsWith('1')) {
    final prefix = digits.substring(1, 2);
    if (const {'0', '1', '2', '5'}.contains(prefix)) return '20$digits';
    return null;
  }

  // Already international: 20 + the ten-digit mobile.
  if (digits.startsWith('20')) {
    return digits.length == 12 ? digits : null;
  }

  // Somewhere else in the world: keep it when it is a plausible full number.
  if (digits.length >= 8 && digits.length <= 15) return digits;
  return null;
}
