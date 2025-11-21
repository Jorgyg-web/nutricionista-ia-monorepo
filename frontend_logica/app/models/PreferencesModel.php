<?php
// app/models/preferencesModel.php
namespace App\Models;

use PDO;

class preferencesModel
{
    private PDO $pdo;

    public function __construct()
    {
        $db = require __DIR__ . '/../../storage/db.php';

        $dsn = sprintf(
            'mysql:host=%s;dbname=%s;charset=%s',
            $db['host'],
            $db['db'],
            $db['charset']
        );

        $this->pdo = new PDO($dsn, $db['user'], $db['pass'], [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        ]);
    }

    /**
     * Guarda o actualiza las preferencias del usuario (likes + intolerances).
     */
    public function save(int $userId, string $likes, string $intolerances, string $focus): void
    {
        $sql = "
            INSERT INTO user_preferences (user_id, likes, intolerances, focus)
            VALUES (:user_id, :likes, :intolerances, :focus)
            ON DUPLICATE KEY UPDATE
                likes = VALUES(likes),
                intolerances = VALUES(intolerances),
                focus = VALUES(focus)
        ";

        $stmt = $this->pdo->prepare($sql);
        $stmt->execute([
            ':user_id'      => $userId,
            ':likes'        => $likes,
            ':intolerances' => $intolerances,
            ':focus'        => $focus,
        ]);
    }
}
