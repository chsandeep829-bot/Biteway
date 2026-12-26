# First Biteway administrator bootstrap

The admin API deliberately has no public endpoint that can grant the caller an administrator role.

1. Create the administrator account through Firebase email/password or Google sign-in at https://admin.s-d.us.ci.
2. Verify that email address.
3. In the Cloudflare dashboard, open **Workers & Pages → D1 → biteway → Console**.
4. Run the following statement after replacing the address with the exact verified Firebase email:

```sql
UPDATE users
SET role = 'admin', status = 'active'
WHERE email = 'YOUR_VERIFIED_ADMIN_EMAIL';
```

5. Sign out and sign back in at https://admin.s-d.us.ci.

Check the result before signing in:

```sql
SELECT email, role, status FROM users
WHERE email = 'YOUR_VERIFIED_ADMIN_EMAIL';
```

Keep administrator access limited to accounts you control. Never expose a route that lets a user set their own role. This bootstrap is a one-time owner-controlled D1 operation.
