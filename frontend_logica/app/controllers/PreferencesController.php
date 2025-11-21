<?php
namespace App\Controllers;

use App\Models\preferencesModel;

class PreferencesController
{
    private preferencesModel $model;

    public function __construct()
    {
        if (session_status() !== PHP_SESSION_ACTIVE) {
            session_start();
        }
        $this->model = new preferencesModel();
    }

    public function save(): void
    {
        header('Content-Type: application/json; charset=utf-8');

        if (!isset($_SESSION['user_id'])) {
            http_response_code(401);
            echo json_encode([
                'ok'    => false,
                'error' => 'No autenticado'
            ]);
            exit;
        }

        try {
            $likes        = trim($_POST['likes'] ?? '');
            $intolerances = trim($_POST['intolerances'] ?? '');
            $focus = isset($_POST['focus']) ? trim($_POST['focus']) : null;
            $this->model->save((int)$_SESSION['user_id'], $likes, $intolerances, $focus);

            echo json_encode(['ok' => true]);
        } catch (\Throwable $e) {
            http_response_code(500);
            echo json_encode([
                'ok'    => false,
                'error' => 'Error interno al guardar preferencias',
                'debug' => $e->getMessage() // si quieres verlo
                // si quieres ver el fallo exacto mientras desarrollas:
                // 'debug' => $e->getMessage()
            ]);
        }
        exit;
    }
}
