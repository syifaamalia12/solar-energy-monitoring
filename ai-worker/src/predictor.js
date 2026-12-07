
/**
 * Fungsi untuk menghitung prediksi energi harian berdasarkan
 * parameter model hasil training Google Colab.
 */

export function predictEnergy(model, input) {

    // 1. Mengambil parameter model
    const { features, coefficients, intercept } = model;

    // 2. Memvalidasi parameter model
    if (
        !Array.isArray(features) ||
        !Array.isArray(coefficients) ||
        features.length !== 4 ||
        coefficients.length !== features.length ||
        !Number.isFinite(intercept)
    ) {
        throw new Error("Parameter model Linear Regression tidak valid");
    }

    // 3. Memulai perhitungan dari intercept
    let prediction = intercept;

    // 4. Menghitung kontribusi setiap fitur
    for (let i = 0; i < features.length; i++) {

        const featureName = features[i];
        const featureValue = input[featureName];
        const coefficient = coefficients[i];

        // Memastikan nilai fitur dan koefisien valid
        if (
            !Number.isFinite(featureValue) ||
            !Number.isFinite(coefficient)
        ) {
            throw new Error(
                `Nilai fitur ${featureName} tidak valid`
            );
        }

        // Menambahkan kontribusi fitur ke hasil prediksi
        prediction += coefficient * featureValue;
    }

    // 5. Memastikan hasil prediksi tidak negatif
    return Math.max(0, prediction);
}
