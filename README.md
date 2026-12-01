# Our Little One — Baby Registry

Aplikasi Baby Registry berbahasa Indonesia, responsif untuk HP/desktop, dengan katalog publik dan reservasi hadiah satu kali.

## Status
- Tampilan katalog dan formulir reservasi sudah dibuat.
- Mode demo menggunakan data contoh ketika Supabase belum dikonfigurasi.
- Backend Supabase disiapkan melalui `supabase.sql`.
- Pengunjung dapat mengusulkan barang; kiriman privat dan hanya tampil di dashboard admin sampai disetujui.
- Nama pemberi kado dan catatan disimpan di tabel privat `registry_reservations`; pengunjung publik tidak mendapat akses SELECT ke tabel ini.
- Fungsi database `reserve_registry_item` mengunci baris item saat reservasi sehingga dua pengunjung tidak dapat memilih hadiah yang sama secara bersamaan.

## Menjalankan lokal
1. Install Node.js versi LTS.
2. Ekstrak project, lalu jalankan `npm install`.
3. Salin `.env.example` menjadi `.env`.
4. Isi `VITE_SUPABASE_URL` dan `VITE_SUPABASE_ANON_KEY` dari Supabase Project Settings → API.
5. Jalankan seluruh isi `supabase.sql` di Supabase → SQL Editor.
6. Buat akun admin di Supabase → Authentication → Users → Add user (email/password). Jangan aktifkan public sign-up.
7. Jalankan `npm run dev`, lalu buka alamat lokal yang ditampilkan Vite.

## Usulan barang dari pengunjung
- Pengunjung mengisi formulir **Usulkan barang**; kiriman masuk sebagai `pending` dan tidak terlihat di katalog publik.
- Admin meninjau kiriman dari **Dashboard admin**, lalu memilih **Setujui** atau **Tolak**.
- Persetujuan menambahkan barang ke katalog dan memperbarui status usulan secara atomik.
- Untuk menambahkan fitur pada project Supabase yang sudah ada, jalankan ulang seluruh `supabase.sql` di SQL Editor.

## Publikasi gratis
1. Push folder project ke repository GitHub pribadi.
2. Import repository di Vercel.
3. Tambahkan environment variables `VITE_SUPABASE_URL` dan `VITE_SUPABASE_ANON_KEY` di pengaturan project Vercel.
4. Deploy. Vercel memberikan URL publik `*.vercel.app` yang bisa dibagikan.
5. Jangan pernah memasukkan Supabase `service_role` key ke frontend. Gunakan hanya anon/publishable key.

## Cara pakai admin
- Buka tombol **Admin** di kanan atas dan login menggunakan akun yang dibuat di Supabase.
- Setelah login, tombol **Tambah barang baru** muncul.
- Isi nama, kategori, deskripsi, harga, URL foto atau unggah foto, serta link pembelian.
- Dashboard admin menampilkan reservasi beserta nama dan catatan pemberi kado.

## Catatan keamanan penting
- Jangan membuat akun pengguna lain sebagai `authenticated` di project Supabase ini. Pada konfigurasi awal ini, role authenticated dipakai untuk admin.
- RLS memisahkan data katalog publik dari data reservasi privat.
- Fungsi reservasi hanya menerima item yang statusnya `available`; reservasi dilakukan atomik di database.
- URL foto publik memang dapat dilihat siapa pun karena digunakan sebagai gambar katalog. Jangan unggah foto pribadi.
