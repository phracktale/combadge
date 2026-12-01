<?php

namespace App\Repository;

use App\Entity\Recording;
use App\Entity\User;
use Doctrine\Bundle\DoctrineBundle\Repository\ServiceEntityRepository;
use Doctrine\ORM\Tools\Pagination\Paginator;
use Doctrine\Persistence\ManagerRegistry;

/**
 * @extends ServiceEntityRepository<Recording>
 */
class RecordingRepository extends ServiceEntityRepository
{
    public const PER_PAGE = 20;

    public function __construct(ManagerRegistry $registry)
    {
        parent::__construct($registry, Recording::class);
    }

    /**
     * Une page des enregistrements d'un utilisateur, du plus récent au plus ancien.
     * La recherche porte sur le titre, le résumé et la transcription.
     *
     * @return Paginator<Recording>
     */
    public function searchForOwner(User $owner, string $search, int $page): Paginator
    {
        $query = $this->createQueryBuilder('r')
            // Même date que celle affichée : le début de l'enregistrement, à défaut sa réception.
            ->addSelect('COALESCE(r.startedAt, r.createdAt) AS HIDDEN sortDate')
            ->andWhere('r.owner = :owner')
            ->setParameter('owner', $owner)
            ->orderBy('sortDate', 'DESC')
            ->addOrderBy('r.id', 'DESC')
            ->setFirstResult(($page - 1) * self::PER_PAGE)
            ->setMaxResults(self::PER_PAGE);

        if ('' !== $search) {
            // LOWER() + LIKE : insensible à la casse aussi bien sur PostgreSQL que sur SQLite.
            $query
                ->andWhere('LOWER(r.title) LIKE :search OR LOWER(r.summary) LIKE :search OR LOWER(r.transcriptText) LIKE :search')
                ->setParameter('search', '%'.mb_strtolower($search).'%');
        }

        return new Paginator($query, fetchJoinCollection: false);
    }
}
