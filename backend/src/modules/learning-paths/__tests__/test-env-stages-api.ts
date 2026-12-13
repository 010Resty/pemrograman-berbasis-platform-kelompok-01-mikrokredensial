// Wajib dievaluasi SEBELUM db/index: mengarahkan pool ke database tes
// TERPISAH (aristoteles_test_stapi), TIDAK PERNAH menyentuh database live.
process.env.DB_NAME = "aristoteles_test_stapi";
