-- Run AFTER you've created your own account in the app.
-- Replace the email with yours. This gives you the "All churches" view in admin.html.
update public.profiles set is_site_admin = true where email = 'YOUR_EMAIL@example.com';
