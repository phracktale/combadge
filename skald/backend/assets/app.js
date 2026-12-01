/*
 * Point d'entrée des assets, compilé par Webpack Encore (yarn build).
 */
import 'bootstrap/dist/css/bootstrap.css';
import './styles/app.css';

/*
 * Amélioration progressive de la page d'un enregistrement : un clic sur un horodatage
 * de la transcription place le lecteur audio de la page à cet instant.
 * Sans JavaScript, le même lien ouvre le fichier audio à cet instant (fragment « #t= »).
 */
const player = document.querySelector('[data-player]');

if (player) {
    document.addEventListener('click', (event) => {
        const link = event.target.closest('[data-seek]');
        if (!link) {
            return;
        }

        event.preventDefault();
        player.currentTime = Number(link.dataset.seek);
        player.play();
    });
}
