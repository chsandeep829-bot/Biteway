# First Biteway administrator bootstrap

The admin API deliberately has no public endpoint that can grant the caller an administrator role.

1. Create the administrator account through Firebase email/password or Google sign-in at https://admin.s-d.us.ci.
2. Verify that email address.
3. In the Cloudflare dashboard, open **Workers & Pages → D1 → biteway → Console**.
4. Run the following statement after replacing the address with the exact verified Firebase email:

```sql
UPDATE users
SET role = 'admin', status = 'active'
WHERE email = 'chsandeep829@gmail.com';
```

5. Sign out and sign back in at https://admin.s-d.us.ci.

Check the result before signing in:

```sql
SELECT email, role, status FROM users
WHERE email = 'YOUR_VERIFIED_ADMIN_EMAIL';
```

Only `chsandeep829@gmail.com` is authorized to be an administrator. The backend also checks this exact email for every admin endpoint; assigning the role to another email will not grant access. Keep this as a one-time owner-controlled D1 operation. Do not create public admin registration.
