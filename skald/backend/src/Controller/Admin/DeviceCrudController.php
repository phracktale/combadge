<?php

namespace App\Controller\Admin;

use App\Entity\Device;
use EasyCorp\Bundle\EasyAdminBundle\Config\Action;
use EasyCorp\Bundle\EasyAdminBundle\Config\Actions;
use EasyCorp\Bundle\EasyAdminBundle\Config\Crud;
use EasyCorp\Bundle\EasyAdminBundle\Controller\AbstractCrudController;
use EasyCorp\Bundle\EasyAdminBundle\Field\AssociationField;
use EasyCorp\Bundle\EasyAdminBundle\Field\DateTimeField;
use EasyCorp\Bundle\EasyAdminBundle\Field\IntegerField;
use EasyCorp\Bundle\EasyAdminBundle\Field\TextField;

/**
 * @extends AbstractCrudController<Device>
 */
class DeviceCrudController extends AbstractCrudController
{
    public static function getEntityFqcn(): string
    {
        return Device::class;
    }

    public function configureCrud(Crud $crud): Crud
    {
        return $crud
            ->setEntityLabelInSingular('Appareil')
            ->setEntityLabelInPlural('Appareils');
    }

    public function configureActions(Actions $actions): Actions
    {
        // Un appareil se crée depuis la page « Appareils » de son propriétaire,
        // seul endroit où le jeton est affiché.
        return $actions->disable(Action::NEW);
    }

    public function configureFields(string $pageName): iterable
    {
        yield TextField::new('name', 'Nom');
        yield AssociationField::new('owner', 'Propriétaire')->hideOnForm();
        yield DateTimeField::new('lastSeenAt', 'Dernier contact')->hideOnForm();
        yield IntegerField::new('batteryPercent', 'Batterie (%)')->hideOnForm();
        yield TextField::new('firmwareVersion', 'Firmware')->hideOnForm();
        yield DateTimeField::new('createdAt', 'Ajouté le')->hideOnForm();
    }
}
