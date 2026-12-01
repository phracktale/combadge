<?php

namespace App\Controller\Admin;

use App\Entity\Recording;
use EasyCorp\Bundle\EasyAdminBundle\Config\Action;
use EasyCorp\Bundle\EasyAdminBundle\Config\Actions;
use EasyCorp\Bundle\EasyAdminBundle\Config\Crud;
use EasyCorp\Bundle\EasyAdminBundle\Controller\AbstractCrudController;
use EasyCorp\Bundle\EasyAdminBundle\Field\AssociationField;
use EasyCorp\Bundle\EasyAdminBundle\Field\ChoiceField;
use EasyCorp\Bundle\EasyAdminBundle\Field\DateTimeField;
use EasyCorp\Bundle\EasyAdminBundle\Field\IdField;
use EasyCorp\Bundle\EasyAdminBundle\Field\TextField;

/**
 * @extends AbstractCrudController<Recording>
 */
class RecordingCrudController extends AbstractCrudController
{
    public static function getEntityFqcn(): string
    {
        return Recording::class;
    }

    public function configureCrud(Crud $crud): Crud
    {
        return $crud
            ->setEntityLabelInSingular('Enregistrement')
            ->setEntityLabelInPlural('Enregistrements')
            ->setDefaultSort(['createdAt' => 'DESC'])
            ->setHelp(Crud::PAGE_INDEX, 'Supprimer un enregistrement efface aussi son fichier audio.');
    }

    public function configureActions(Actions $actions): Actions
    {
        // Les enregistrements ne viennent que des insignes.
        return $actions->disable(Action::NEW);
    }

    public function configureFields(string $pageName): iterable
    {
        yield IdField::new('id', 'N°')->hideOnForm();
        yield TextField::new('title', 'Titre');
        yield AssociationField::new('owner', 'Propriétaire')->hideOnForm();
        yield AssociationField::new('device', 'Appareil')->hideOnForm();
        yield ChoiceField::new('status', 'Statut')
            ->formatValue(static fn ($value, Recording $recording): string => $recording->getStatus()->label())
            ->hideOnForm();
        yield DateTimeField::new('createdAt', 'Reçu le')->hideOnForm();
    }
}
