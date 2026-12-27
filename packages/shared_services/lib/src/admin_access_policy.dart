import 'package:firebase_auth/firebase_auth.dart';

class BitewayAdminAccess {
  static const allowedEmail = 'chsandeep829@gmail.com';

  static bool hasAllowedEmail(User? user) {
    return user?.email?.trim().toLowerCase() == allowedEmail;
  }

  static bool isAuthorized(User? user) {
    return hasAllowedEmail(user) && user?.emailVerified == true;
  }
}
