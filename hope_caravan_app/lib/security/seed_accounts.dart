import 'password.dart';

/// The shared training password shipped through v1.2.0.
///
/// It stays here only so an upgrade can recognise accounts that were never
/// given their own password. The replacement secrets are not in the app:
/// only the SHA-256 of `hcs-<username>|<password>` is.
const String kRetiredTrainingPassword = 'Hope@2026';

/// New seeded password hashes, keyed by username. Salt is `hcs-<username>`.
const Map<String, String> kSeededPasswordHashes = {
  'admin': 'e8a71289624ae323b176e3d0259901b6d56e25401289cad41d117b6858b67d95',
  'director': '35d0d074d096327935375c114b47f71ccf3ed387834dc6d1dc778c63ef7e0a3d',
  'viewer': '269d9d1597f57024e6e96a7e4b37ac18efc62106029aee9b6170771b7b44a5de',
  'doctor.twl': 'cf92da1d64c9e1cb0a6aaf933ce0524b4838be4f98ad853c64aa10f06a32c31d',
  'nurse.twl': 'd34899c9e18046a54a703948c20d60708ccbe433935c7e647ed366fdd6fa527f',
  'pharmacy.twl': 'c0a9dcf39f264f97421b4ae2fb51dd579d21abe1fe8510a6fc8b603560483de1',
  'lab.twl': 'be00e6d25bdab73d8042a7361da46ee7a4b7cf0b5a6c08946e28914da4d7d5aa',
  'doctor.fsr': '18e2f6912df6a342f2274b32c69e8f3b62b9ad10abc6bb36bcb4ef218aceae0a',
  'nurse.fsr': 'aa315345e7a1eb422a509e285c0d419dcaec57a392e64058154c4e09e3845527',
  'pharmacy.fsr': '0cee3460b3fff8973fb5b49596de53483166f73e9ec521d94432fbe91cb7a2b0',
  'lab.fsr': '36cb94efe1f51ed815a80e8ece8ac24ba0efccbb6e408c5381dc1c4216ffc43d',
  'doctor.gen': '06b6604819e9b116cdbcb46bf57aff69e61e3090cf1ee9fc25612263dc86b130',
  'nurse.gen': 'b854ce8de0d1e1207c609a25fb2083ce385039a7f8e379018fabac6ec2a179eb',
  'pharmacy.gen': 'e6d2c163f58cb49fdf1cde82701a70c2e555814145ba41e502173ebea19f5c10',
  'lab.gen': '60ce665b1ac7e3aa31b18e559ae115fbce4145b636f072cf2b623cb8b6b6bb7a',
  'doctor.zal': '35aa45f4dccd5913b17fbd4af6cbe09404d1fce338d3292067810177f19836d2',
  'nurse.zal': '92effd0b70c166745d185269d5b2b2797022af0b413b4ec84a442e631b08000e',
  'pharmacy.zal': '3b5644693ee8d5c2648ed5a348483134249c257ba5b50fc59682f583d0cf65d3',
  'lab.zal': '7a21140c1014b77286337105cfee5c3b1e3ec1e080ab86d44659519f186b6d29',
  'doctor.nyl': '941ae0331f9f82dd9ab9ee10f02e35422ad97bf84fa74bdc75bf30c428a6fff9',
  'nurse.nyl': '83bf6f630ec8e50be1d3e2591010a8c496e867fbd130d87e987b69fe8fd2f182',
  'pharmacy.nyl': 'af95223e727a605c465658dc56d5569305ffe1d2692f2902930070eb1a468c4f',
  'lab.nyl': '6821c935b8e4c36a6d54911fb67895d43d3809cc86c4d0ecd909e25492dc38ed',
};

class RotatedPassword {
  const RotatedPassword({required this.hash, required this.salt});

  final String hash;
  final String salt;
}

/// Returns the new hash when this seeded account still uses the retired
/// training password. A custom password, or an unknown username, returns null
/// so the upgrade does not overwrite it.
RotatedPassword? replacementForRetiredAccount({
  required String username,
  required String salt,
  required String hash,
}) {
  final next = kSeededPasswordHashes[username];
  if (next == null || salt.isEmpty || hash.isEmpty) return null;
  if (!verifyPassword(kRetiredTrainingPassword, salt, hash)) return null;
  return RotatedPassword(hash: next, salt: 'hcs-$username');
}
