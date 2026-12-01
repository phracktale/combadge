import Encore from '@symfony/webpack-encore';

// Utile aux outils qui lisent ce fichier sans passer par la commande « encore ».
if (!Encore.isRuntimeEnvironmentConfigured()) {
    Encore.configureRuntimeEnvironment(process.env.NODE_ENV || 'dev');
}

Encore
    // Les fichiers compilés vont dans public/build/, servis sous /build.
    .setOutputPath('public/build/')
    .setPublicPath('/build')

    // Une seule entrée : assets/app.js, qui importe aussi les feuilles de style.
    .addEntry('app', './assets/app.js')

    .splitEntryChunks()
    .enableSingleRuntimeChunk()
    .cleanupOutputBeforeBuild()
    .enableSourceMaps(!Encore.isProduction())
    // Noms de fichiers avec empreinte en production (app.abc123.css) : cache navigateur sans risque.
    .enableVersioning(Encore.isProduction())

    // Minification des CSS en production.
    .configureCssMinimizerPlugin((options, MinimizerPlugin) => {
        options.minify = MinimizerPlugin.lightningCssMinify;
    })
;

export default await Encore.getWebpackConfig();
