-- GUNDUA | 2.ª entrega
-- Consultas para explorar os dados da aplicação e demonstrar o funcionamento da base de dados.
-- Cada consulta pode ser executada separadamente no MySQL Workbench.

USE gundua;

-- 1. Quantos locais existem em cada categoria?
-- Ajuda-nos a perceber que tipos de espaços estão mais representados na aplicação.
SELECT
    p.category AS categoria,
    COUNT(*) AS total_locais
FROM places AS p
GROUP BY p.category
ORDER BY total_locais DESC, categoria;

-- 2. Favoritos guardados pelos utilizadores.
-- Mostra os nomes das pessoas e dos locais, em vez de apenas os seus identificadores.
SELECT
    u.name AS utilizador,
    p.name AS local,
    p.category AS categoria,
    f.created_at AS data_favorito
FROM favorites AS f
JOIN users AS u ON u.id = f.user_id
JOIN places AS p ON p.id = f.place_id
ORDER BY f.created_at DESC;

-- 3. Lugares mais bem avaliados pelos utilizadores do GUNDUA.
-- Calcula a média das classificações e indica quantas avaliações recebeu cada local.
SELECT
    p.name AS local,
    p.category AS categoria,
    ROUND(AVG(r.rating), 2) AS media_gundua,
    COUNT(*) AS total_avaliacoes
FROM reviews AS r
JOIN places AS p ON p.id = r.place_id
GROUP BY p.id, p.name, p.category
HAVING COUNT(*) >= 1
ORDER BY media_gundua DESC, total_avaliacoes DESC, p.name;

-- 4. Locais cujos detalhes foram mais consultados nos últimos sete dias.
-- Conta aberturas de páginas, não visitas físicas aos locais.
SELECT
    p.name AS local,
    COUNT(*) AS aberturas_detalhes
FROM page_views AS pv
JOIN places AS p ON p.id = pv.place_id
WHERE pv.viewed_at >= UTC_TIMESTAMP(3) - INTERVAL 7 DAY
GROUP BY p.id, p.name
ORDER BY aberturas_detalhes DESC, p.name;

-- 5. Experiências partilhadas na aplicação.
-- Apresenta quem publicou, o local associado e um pequeno excerto do texto.
SELECT
    u.name AS autor,
    p.name AS local,
    e.title AS experiencia,
    LEFT(e.description, 120) AS resumo,
    e.created_at AS publicacao
FROM experiences AS e
JOIN users AS u ON u.id = e.user_id
JOIN places AS p ON p.id = e.place_id
ORDER BY e.created_at DESC;

-- 6. Utilizadores que guardaram pelo menos dois favoritos.
-- Permite identificar contas que já estão a utilizar esta funcionalidade.
SELECT
    u.name AS utilizador,
    COUNT(*) AS favoritos
FROM users AS u
JOIN favorites AS f ON f.user_id = u.id
GROUP BY u.id, u.name
HAVING COUNT(*) >= 2
ORDER BY favoritos DESC;

-- 7. Locais que ainda não foram marcados como visitados.
-- Pode ser útil para sugerir espaços menos explorados.
SELECT
    p.name,
    p.category
FROM places AS p
WHERE NOT EXISTS (
    SELECT 1
    FROM visits AS v
    WHERE v.place_id = p.id
)
ORDER BY p.name;

-- 8. Categorias mais guardadas nos favoritos.
-- Além do número de favoritos, mostra quantos utilizadores diferentes os guardaram.
SELECT
    p.category AS categoria,
    COUNT(*) AS total_favoritos,
    COUNT(DISTINCT f.user_id) AS utilizadores_distintos
FROM favorites AS f
JOIN places AS p ON p.id = f.place_id
GROUP BY p.category
ORDER BY total_favoritos DESC, categoria;

-- 9. Resumo da atividade de cada utilizador.
-- Conta favoritos, visitas, avaliações e experiências sem duplicar valores entre tabelas.
WITH fav AS (
    SELECT user_id, COUNT(*) AS n
    FROM favorites
    GROUP BY user_id
),
vis AS (
    SELECT user_id, COUNT(*) AS n
    FROM visits
    GROUP BY user_id
),
rev AS (
    SELECT user_id, COUNT(*) AS n
    FROM reviews
    GROUP BY user_id
),
exp AS (
    SELECT user_id, COUNT(*) AS n
    FROM experiences
    GROUP BY user_id
)
SELECT
    u.name,
    COALESCE(fav.n, 0) AS favoritos,
    COALESCE(vis.n, 0) AS visitas,
    COALESCE(rev.n, 0) AS avaliacoes,
    COALESCE(exp.n, 0) AS experiencias
FROM users AS u
LEFT JOIN fav ON fav.user_id = u.id
LEFT JOIN vis ON vis.user_id = u.id
LEFT JOIN rev ON rev.user_id = u.id
LEFT JOIN exp ON exp.user_id = u.id
ORDER BY experiencias DESC, favoritos DESC, u.name;

-- 10. Os três locais com mais visualizações em cada categoria.
-- Primeiro conta as aberturas; depois cria uma classificação dentro de cada categoria.
WITH contagens AS (
    SELECT
        p.id,
        p.name,
        p.category,
        COUNT(pv.id) AS total
    FROM places AS p
    LEFT JOIN page_views AS pv ON pv.place_id = p.id
    GROUP BY p.id, p.name, p.category
),
classificados AS (
    SELECT
        name,
        category,
        total,
        ROW_NUMBER() OVER (
            PARTITION BY category
            ORDER BY total DESC, name
        ) AS posicao
    FROM contagens
)
SELECT
    category,
    name,
    total,
    posicao
FROM classificados
WHERE posicao <= 3
ORDER BY category, posicao;

-- 11. Locais que a mesma pessoa guardou nos favoritos e marcou como visitados.
-- Cruza as duas ações para mostrar os espaços pelos quais houve maior interesse.
SELECT
    u.name AS utilizador,
    p.name AS local,
    v.visited_at AS visita
FROM favorites AS f
JOIN visits AS v
    ON v.user_id = f.user_id AND v.place_id = f.place_id
JOIN users AS u ON u.id = f.user_id
JOIN places AS p ON p.id = f.place_id
ORDER BY u.name, p.name;

-- 12. Os 20 locais mais próximos do centro de Lisboa.
-- A distância é aproximada, em quilómetros, e calculada a partir das coordenadas.
SELECT
    p.name,
    p.category,
    ROUND(
        6371 * 2 * ASIN(SQRT(
            POWER(SIN(RADIANS(p.latitude - 38.7223) / 2), 2)
            + COS(RADIANS(38.7223)) * COS(RADIANS(p.latitude))
            * POWER(SIN(RADIANS(p.longitude - (-9.1393)) / 2), 2)
        )),
        2
    ) AS distancia_km
FROM places AS p
WHERE p.latitude IS NOT NULL
  AND p.longitude IS NOT NULL
ORDER BY distancia_km ASC
LIMIT 20;

-- 13. Localização escolhida por cada utilizador.
-- Permite verificar se a preferência foi definida manualmente ou através do GPS.
SELECT
    u.name AS utilizador,
    sl.label AS local_escolhido,
    CASE
        WHEN sl.is_device_location = 1 THEN 'GPS'
        ELSE 'Manual'
    END AS origem
FROM users AS u
LEFT JOIN selected_locations AS sl ON sl.user_id = u.id
ORDER BY u.name;

-- 14. Experiências publicadas por mês e por categoria.
-- Ajuda a perceber quando há mais partilhas e que tipos de locais são mencionados.
SELECT
    DATE_FORMAT(e.created_at, '%Y-%m') AS mes,
    p.category AS categoria,
    COUNT(*) AS publicacoes
FROM experiences AS e
JOIN places AS p ON p.id = e.place_id
GROUP BY DATE_FORMAT(e.created_at, '%Y-%m'), p.category
ORDER BY mes DESC, publicacoes DESC;

-- 15. Ligações entre exploradores.
SELECT a.name AS seguidor, b.name AS seguido
FROM user_follows f
JOIN users a ON a.id = f.follower_id
JOIN users b ON b.id = f.followed_id
ORDER BY a.name, b.name;

-- 16. Experiências com mais gostos.
SELECT e.title, u.name AS autor, COUNT(l.user_id) AS gostos
FROM experiences e
JOIN users u ON u.id = e.user_id
LEFT JOIN experience_likes l ON l.experience_id = e.id
GROUP BY e.id, e.title, u.name
ORDER BY gostos DESC, e.title;

-- Afinidade: contas que autorizaram a utilização dos seus dados no cálculo.
SELECT u.name, m.enabled, m.updated_at
FROM social_match_preferences m JOIN users u ON u.id = m.user_id
WHERE m.enabled = TRUE;

-- Notificações por ler, agrupadas por destinatário (consulta administrativa).
SELECT u.name, COUNT(*) AS por_ler
FROM social_notifications n JOIN users u ON u.id = n.recipient_id
WHERE n.read_at IS NULL GROUP BY u.id, u.name;
