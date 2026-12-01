<?php

namespace App\Controller\Admin;

use EasyCorp\Bundle\EasyAdminBundle\Attribute\AdminDashboard;
use EasyCorp\Bundle\EasyAdminBundle\Config\Crud;
use EasyCorp\Bundle\EasyAdminBundle\Config\Dashboard;
use EasyCorp\Bundle\EasyAdminBundle\Config\MenuItem;
use EasyCorp\Bundle\EasyAdminBundle\Controller\AbstractDashboardController;
use Symfony\Component\DependencyInjection\Attribute\Autowire;
use Symfony\Component\HttpFoundation\Response;

/**
 * Administration (EasyAdmin), réservée à ROLE_ADMIN par config/packages/security.yaml.
 */
#[AdminDashboard(routePath: '/admin', routeName: 'admin')]
class DashboardController extends AbstractDashboardController
{
    public function __construct(
        #[Autowire(env: 'SKALD_TIMEZONE')]
        private readonly string $timezone,
    ) {
    }

    public function index(): Response
    {
        return $this->redirectToRoute('admin_user_index');
    }

    public function configureDashboard(): Dashboard
    {
        return Dashboard::new()->setTitle('Skald — Administration');
    }

    public function configureCrud(): Crud
    {
        // Mêmes dates que dans le reste de l'interface.
        return parent::configureCrud()->setTimezone($this->timezone);
    }

    public function configureMenuItems(): iterable
    {
        yield MenuItem::linkTo(UserCrudController::class, 'Utilisateurs', 'fa fa-user');
        yield MenuItem::linkTo(DeviceCrudController::class, 'Appareils', 'fa fa-microchip');
        yield MenuItem::linkTo(RecordingCrudController::class, 'Enregistrements', 'fa fa-microphone');
        yield MenuItem::section();
        yield MenuItem::linkToRoute('Retour à Skald', 'fa fa-arrow-left', 'home');
    }
}
