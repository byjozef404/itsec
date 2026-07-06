# ITSecurity.az

IT təhlükəsizlik və avadanlıq satışı üçün tam funksional veb tətbiq (React + Vite + Supabase).

## 1) Supabase quraşdırılması

1. [supabase.com](https://supabase.com) saytında yeni layihə yaradın (və ya mövcud layihənizi istifadə edin).
2. **SQL Editor** bölməsinə keçin → **New query** → bu repodakı **`SUPABASE_SETUP.sql`** faylının tam məzmununu yapışdırın → **Run**.
   - Bu fayl bütün cədvəlləri (categories, products, orders və s.), təhlükəsizlik qaydalarını (RLS), şəkil anbarlarını (Storage buckets) və real-vaxt (Realtime) sinxronizasiyanı avtomatik qurur.
   - Faylı bir neçə dəfə işə salmaq təhlükəsizdir (idempotent).
3. **Project Settings → API** bölməsindən `Project URL` və `anon public` açarını kopyalayın.
4. Saytda `/auth` səhifəsindən öz e-poçtunuzla qeydiyyatdan keçin, sonra SQL Editor-da bunu işə salaraq özünüzü admin edin:
   ```sql
   update public.profiles set role = 'admin' where email = 'sizin-emailiniz@example.com';
   ```

## 2) Yerli inkişaf (local development)

```bash
cp .env.example .env
# .env faylını açıb VITE_SUPABASE_URL və VITE_SUPABASE_ANON_KEY dəyərlərini yazın
npm install
npm run dev
```

## 3) Vercel-də yayımlama (deploy)

1. Bu layihəni GitHub-a yükləyin (və ya birbaşa Vercel CLI ilə `vercel` əmrini işə salın).
2. [vercel.com](https://vercel.com) → **Add New Project** → GitHub reponuzu seçin.
3. Vercel avtomatik olaraq **Framework: Vite** aşkarlayacaq (repo daxilindəki `vercel.json` bunu təsdiqləyir):
   - Build Command: `npm run build`
   - Output Directory: `dist`
4. **Environment Variables** bölməsinə aşağıdakıları əlavə edin (Production + Preview + Development):
   - `VITE_SUPABASE_URL`
   - `VITE_SUPABASE_ANON_KEY`
5. **Deploy** düyməsinə basın. Bir neçə dəqiqə sonra sayt tam işlək halda online olacaq.

> Qeyd: Bu React tətbiqi tək-səhifəli tətbiqdir (SPA) — bütün URL-lər `index.html`-ə yönləndirilir. Bu, `vercel.json` faylında artıq konfiqurasiya olunub, əlavə heç nə etməyə ehtiyac yoxdur.

## 4) Admin panel

- `/admin` — Dashboard
- `/admin/products` — Məhsullar
- `/admin/categories` — **Kateqoriyalar** (yeni əlavə olundu: yaratma, redaktə, alt-kateqoriya, şəkil, aktiv/deaktiv, silmə)
- `/admin/orders`, `/admin/customers`, `/admin/banners`, `/admin/blog`, `/admin/quotes`, `/admin/reports`

Yalnız `profiles.role = 'admin'` olan istifadəçilər admin panelə daxil ola bilər.
