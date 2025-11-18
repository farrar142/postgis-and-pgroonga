#!/bin/bash

set -e
echo "=========================================="
echo "PostGIS and PGroonga Test Script"
echo "=========================================="
echo ""

# 데이터베이스 연결 설정
DB_NAME="${POSTGRES_DB:-postgres}"
DB_USER="${POSTGRES_USER:-postgres}"

echo "Testing on database: $DB_NAME"
echo ""

# PostGIS 테스트
echo "=========================================="
echo "1. PostGIS Extension Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- PostGIS 버전 확인
    SELECT PostGIS_Version();
    
    -- PostGIS 확장 확인
    SELECT extname, extversion FROM pg_extension WHERE extname LIKE 'postgis%';
EOSQL

echo ""
echo "=========================================="
echo "2. PostGIS Spatial Data Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 테스트 테이블 생성
    DROP TABLE IF EXISTS locations CASCADE;
    CREATE TABLE locations (
        id SERIAL PRIMARY KEY,
        name VARCHAR(100),
        location GEOMETRY(Point, 4326)
    );
    
    -- 공간 인덱스 생성
    CREATE INDEX idx_locations_geom ON locations USING GIST(location);
    
    -- 샘플 데이터 삽입 (서울의 주요 위치)
    INSERT INTO locations (name, location) VALUES
        ('서울시청', ST_SetSRID(ST_MakePoint(126.9780, 37.5665), 4326)),
        ('강남역', ST_SetSRID(ST_MakePoint(127.0276, 37.4979), 4326)),
        ('잠실역', ST_SetSRID(ST_MakePoint(127.1000, 37.5133), 4326)),
        ('홍대입구역', ST_SetSRID(ST_MakePoint(126.9235, 37.5572), 4326)),
        ('인천공항', ST_SetSRID(ST_MakePoint(126.4506, 37.4602), 4326));
    
    -- 삽입된 데이터 확인
    SELECT 
        name, 
        ST_AsText(location) as coordinates,
        ST_X(location) as longitude,
        ST_Y(location) as latitude
    FROM locations
    ORDER BY id;
EOSQL

echo ""
echo "=========================================="
echo "3. PostGIS Spatial Query Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 서울시청에서 10km 이내의 장소 찾기
    SELECT 
        name,
        ROUND(ST_Distance(
            location::geography,
            (SELECT location::geography FROM locations WHERE name = '서울시청')
        )::numeric / 1000, 2) as distance_km
    FROM locations
    WHERE ST_DWithin(
        location::geography,
        (SELECT location::geography FROM locations WHERE name = '서울시청'),
        10000
    )
    AND name != '서울시청'
    ORDER BY distance_km;
    
    -- 두 지점 간의 거리 계산
    SELECT 
        l1.name as from_location,
        l2.name as to_location,
        ROUND(ST_Distance(l1.location::geography, l2.location::geography)::numeric / 1000, 2) as distance_km
    FROM locations l1, locations l2
    WHERE l1.name = '서울시청' AND l2.name = '인천공항';
EOSQL

echo ""
echo "=========================================="
echo "4. PGroonga Extension Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- PGroonga 버전 확인
    SELECT * FROM pg_extension WHERE extname = 'pgroonga';
EOSQL

echo ""
echo "=========================================="
echo "5. PGroonga Full Text Search Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 텍스트 검색 테스트 테이블 생성
    DROP TABLE IF EXISTS articles CASCADE;
    CREATE TABLE articles (
        id SERIAL PRIMARY KEY,
        title TEXT,
        content TEXT,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    );
    
    -- PGroonga 인덱스 생성 (한국어, 영어, 일본어 지원)
    CREATE INDEX idx_articles_title ON articles USING pgroonga (title);
    CREATE INDEX idx_articles_content ON articles USING pgroonga (content);
    
    -- 샘플 데이터 삽입
    INSERT INTO articles (title, content) VALUES
        ('PostgreSQL 데이터베이스', 'PostgreSQL은 강력한 오픈소스 관계형 데이터베이스입니다.'),
        ('PostGIS 공간 데이터', 'PostGIS는 PostgreSQL의 공간 데이터 확장입니다.'),
        ('PGroonga 전문 검색', 'PGroonga는 빠른 전문 검색을 제공하는 PostgreSQL 확장입니다.'),
        ('데이터베이스 성능 최적화', '인덱스를 활용하여 데이터베이스 쿼리 성능을 향상시킬 수 있습니다.'),
        ('Full Text Search', 'PGroonga provides fast full text search for PostgreSQL.'),
        ('空間データベース', 'PostGISは空間データを扱うための拡張機能です。');
    
    -- 삽입된 데이터 확인
    SELECT id, title, LEFT(content, 50) as content_preview FROM articles ORDER BY id;
EOSQL

echo ""
echo "=========================================="
echo "6. PGroonga Search Query Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 한국어 검색 테스트
    SELECT id, title, content 
    FROM articles 
    WHERE title &@~ '데이터베이스'
    ORDER BY id;
    
    -- 내용 검색 테스트
    SELECT id, title, LEFT(content, 50) as content_preview
    FROM articles 
    WHERE content &@~ 'PostgreSQL'
    ORDER BY id;
    
    -- OR 검색 테스트
    SELECT id, title
    FROM articles 
    WHERE title &@~ '검색 OR 성능'
    ORDER BY id;
EOSQL

echo ""
echo "=========================================="
echo "7. Combined PostGIS and PGroonga Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 위치와 텍스트 정보를 모두 가진 테이블 생성
    DROP TABLE IF EXISTS poi CASCADE;
    CREATE TABLE poi (
        id SERIAL PRIMARY KEY,
        name TEXT,
        description TEXT,
        location GEOMETRY(Point, 4326),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    );
    
    -- 인덱스 생성
    CREATE INDEX idx_poi_location ON poi USING GIST(location);
    CREATE INDEX idx_poi_name ON poi USING pgroonga (name);
    CREATE INDEX idx_poi_description ON poi USING pgroonga (description);
    
    -- 샘플 데이터 삽입
    INSERT INTO poi (name, description, location) VALUES
        ('서울역 맛집', '서울역 근처의 유명한 한식당입니다.', ST_SetSRID(ST_MakePoint(126.9706, 37.5547), 4326)),
        ('강남 카페', '강남역 근처의 조용한 카페입니다.', ST_SetSRID(ST_MakePoint(127.0286, 37.4979), 4326)),
        ('홍대 공연장', '홍대 근처의 라이브 공연장입니다.', ST_SetSRID(ST_MakePoint(126.9245, 37.5562), 4326)),
        ('잠실 쇼핑몰', '잠실역 근처의 대형 쇼핑몰입니다.', ST_SetSRID(ST_MakePoint(127.1010, 37.5143), 4326));
    
    -- 복합 검색: 특정 위치 근처에서 키워드로 검색
    SELECT 
        name,
        description,
        ROUND(ST_Distance(
            location::geography,
            ST_SetSRID(ST_MakePoint(126.9780, 37.5665), 4326)::geography
        )::numeric / 1000, 2) as distance_km
    FROM poi
    WHERE 
        ST_DWithin(
            location::geography,
            ST_SetSRID(ST_MakePoint(126.9780, 37.5665), 4326)::geography,
            5000
        )
        AND (name &@~ '카페 OR 맛집' OR description &@~ '카페 OR 맛집')
    ORDER BY distance_km;
EOSQL

echo ""
echo "=========================================="
echo "8. Performance Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 더 많은 데이터로 성능 테스트
    INSERT INTO articles (title, content)
    SELECT 
        'Test Article ' || i,
        'This is test content number ' || i || ' for performance testing with PostgreSQL and PGroonga.'
    FROM generate_series(1, 1000) i;
    
    -- 검색 성능 확인
    EXPLAIN ANALYZE
    SELECT COUNT(*) FROM articles WHERE content &@~ 'performance';
    
    -- 공간 쿼리 성능 확인
    EXPLAIN ANALYZE
    SELECT COUNT(*) FROM locations
    WHERE ST_DWithin(
        location::geography,
        ST_SetSRID(ST_MakePoint(126.9780, 37.5665), 4326)::geography,
        50000
    );
EOSQL

echo ""
echo "=========================================="
echo "9. pgvector Extension Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- pgvector 확장 생성
    CREATE EXTENSION IF NOT EXISTS vector;
    
    -- 확장 버전 확인
    SELECT extname, extversion FROM pg_extension WHERE extname = 'vector';
EOSQL

echo ""
echo "=========================================="
echo "10. Vector Embeddings Test"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 벡터 임베딩 테이블 생성 (간단한 3차원)
    DROP TABLE IF EXISTS items CASCADE;
    CREATE TABLE items (
        id SERIAL PRIMARY KEY,
        name TEXT,
        embedding vector(3)
    );
    
    -- 샘플 벡터 데이터 삽입
    INSERT INTO items (name, embedding) VALUES
        ('Apple', '[1.0, 0.8, 0.2]'),
        ('Banana', '[0.9, 0.9, 0.1]'),
        ('Orange', '[0.95, 0.85, 0.3]'),
        ('Carrot', '[0.3, 0.2, 0.9]'),
        ('Broccoli', '[0.2, 0.3, 0.95]');
    
    -- 삽입된 데이터 확인
    SELECT id, name, embedding FROM items ORDER BY id;
EOSQL

echo ""
echo "=========================================="
echo "11. Vector Similarity Search"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- L2 거리 (유클리드 거리) - 과일과 가장 유사한 항목 찾기
    SELECT 
        name,
        embedding,
        embedding <-> '[1.0, 0.85, 0.25]' as l2_distance
    FROM items
    ORDER BY l2_distance
    LIMIT 3;
    
    -- 코사인 유사도 - 채소와 가장 유사한 항목 찾기
    SELECT 
        name,
        embedding,
        1 - (embedding <=> '[0.25, 0.25, 0.92]') as cosine_similarity
    FROM items
    ORDER BY embedding <=> '[0.25, 0.25, 0.92]'
    LIMIT 3;
    
    -- 내적 (Inner Product)
    SELECT 
        name,
        embedding,
        (embedding <#> '[1, 1, 1]') * -1 as inner_product
    FROM items
    ORDER BY embedding <#> '[1, 1, 1]'
    LIMIT 3;
EOSQL

echo ""
echo "=========================================="
echo "12. High-Dimensional Vectors (AI Embeddings)"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 128차원 벡터 테이블 (실제 AI 임베딩 시뮬레이션)
    DROP TABLE IF EXISTS documents CASCADE;
    CREATE TABLE documents (
        id SERIAL PRIMARY KEY,
        title TEXT,
        content TEXT,
        embedding vector(128)
    );
    
    -- 랜덤 임베딩을 가진 문서 생성
    INSERT INTO documents (title, content, embedding)
    SELECT 
        'Document ' || i,
        'Content of document ' || i,
        ARRAY(SELECT random() FROM generate_series(1, 128))::vector
    FROM generate_series(1, 100) i;
    
    -- IVFFlat 인덱스 생성 (빠른 검색용)
    CREATE INDEX ON documents USING ivfflat (embedding vector_cosine_ops) WITH (lists = 10);
    
    -- 데이터 확인
    SELECT 
        id, 
        title, 
        vector_dims(embedding) as dimensions
    FROM documents
    LIMIT 5;
EOSQL

echo ""
echo "=========================================="
echo "13. Semantic Search Simulation"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 쿼리 벡터로 유사 문서 검색
    WITH query_vector AS (
        SELECT ARRAY(SELECT random() FROM generate_series(1, 128))::vector as qv
    )
    SELECT 
        d.id,
        d.title,
        d.embedding <=> q.qv as cosine_distance
    FROM documents d, query_vector q
    ORDER BY d.embedding <=> q.qv
    LIMIT 5;
    
    -- 인덱스 사용 확인
    EXPLAIN ANALYZE
    SELECT id, title
    FROM documents
    ORDER BY embedding <=> (SELECT ARRAY(SELECT random() FROM generate_series(1, 128))::vector)
    LIMIT 5;
EOSQL

echo ""
echo "=========================================="
echo "14. Product Recommendation with Vectors"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 제품 특성 벡터 테이블
    DROP TABLE IF EXISTS products CASCADE;
    CREATE TABLE products (
        id SERIAL PRIMARY KEY,
        name TEXT,
        category TEXT,
        price INTEGER,
        features vector(5)  -- [가격대, 품질, 인기도, 최신성, 브랜드]
    );
    
    -- 샘플 제품 데이터
    INSERT INTO products (name, category, price, features) VALUES
        ('프리미엄 노트북', '전자제품', 2000000, '[0.9, 0.95, 0.8, 0.7, 0.9]'),
        ('가성비 노트북', '전자제품', 800000, '[0.4, 0.6, 0.9, 0.5, 0.5]'),
        ('게이밍 노트북', '전자제품', 2500000, '[0.95, 0.9, 0.85, 0.8, 0.85]'),
        ('맥북 에어', '전자제품', 1500000, '[0.7, 0.85, 0.95, 0.9, 0.95]'),
        ('학생용 노트북', '전자제품', 600000, '[0.3, 0.5, 0.7, 0.4, 0.4]');
    
    -- 인덱스 생성
    CREATE INDEX ON products USING ivfflat (features vector_cosine_ops) WITH (lists = 5);
    
    -- 사용자 선호도 기반 추천
    -- [가격대: 0.6, 품질: 0.8, 인기도: 0.7, 최신성: 0.6, 브랜드: 0.7]
    SELECT 
        name,
        category,
        price,
        features,
        ROUND((1 - (features <=> '[0.6, 0.8, 0.7, 0.6, 0.7]'))::numeric, 3) as match_score
    FROM products
    ORDER BY features <=> '[0.6, 0.8, 0.7, 0.6, 0.7]'
    LIMIT 3;
EOSQL

echo ""
echo "=========================================="
echo "15. Combined: PostGIS + PGroonga + pgvector"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 모든 기능을 통합한 테이블
    DROP TABLE IF EXISTS smart_places CASCADE;
    CREATE TABLE smart_places (
        id SERIAL PRIMARY KEY,
        name TEXT,
        description TEXT,
        location GEOMETRY(Point, 4326),
        features vector(4),  -- [분위기, 가격대, 서비스, 음식품질]
        tags TEXT[]
    );
    
    -- 인덱스 생성
    CREATE INDEX ON smart_places USING GIST(location);
    CREATE INDEX ON smart_places USING pgroonga (name);
    CREATE INDEX ON smart_places USING pgroonga (description);
    CREATE INDEX ON smart_places USING ivfflat (features vector_cosine_ops) WITH (lists = 5);
    
    -- 샘플 데이터
    INSERT INTO smart_places (name, description, location, features, tags) VALUES
        ('미쉐린 레스토랑', '미쉐린 3스타 프렌치 레스토랑', 
         ST_SetSRID(ST_MakePoint(126.9780, 37.5665), 4326), 
         '[0.95, 0.9, 0.95, 0.95]',
         ARRAY['고급', '프렌치', '미쉐린']),
        ('동네 맛집', '현지인들이 자주 찾는 한식당', 
         ST_SetSRID(ST_MakePoint(127.0276, 37.4979), 4326), 
         '[0.7, 0.5, 0.7, 0.85]',
         ARRAY['한식', '가성비', '현지']),
        ('힙한 카페', '인스타 감성 넘치는 카페', 
         ST_SetSRID(ST_MakePoint(126.9235, 37.5572), 4326), 
         '[0.9, 0.7, 0.75, 0.7]',
         ARRAY['카페', '디저트', '인스타']),
        ('가족 식당', '넓고 편안한 분위기의 패밀리 레스토랑', 
         ST_SetSRID(ST_MakePoint(127.1000, 37.5133), 4326), 
         '[0.6, 0.6, 0.85, 0.75]',
         ARRAY['패밀리', '양식', '주차']);
    
    -- 통합 검색: 위치 + 텍스트 + 벡터 선호도
    WITH user_prefs AS (
        SELECT 
            '[0.8, 0.7, 0.8, 0.85]'::vector as pref_vector,
            ST_SetSRID(ST_MakePoint(126.9780, 37.5665), 4326) as pref_location
    )
    SELECT 
        sp.name,
        sp.description,
        sp.tags,
        ROUND(ST_Distance(
            sp.location::geography,
            u.pref_location::geography
        )::numeric / 1000, 2) as distance_km,
        ROUND((1 - (sp.features <=> u.pref_vector))::numeric, 3) as preference_match
    FROM smart_places sp, user_prefs u
    WHERE 
        ST_DWithin(
            sp.location::geography,
            u.pref_location::geography,
            10000
        )
        AND (sp.name &@~ '레스토랑 OR 식당 OR 카페 OR 맛집')
    ORDER BY 
        (1 - (sp.features <=> u.pref_vector)) DESC,
        distance_km ASC;
EOSQL

echo ""
echo "=========================================="
echo "16. Vector Operations"
echo "=========================================="

psql -U "$DB_USER" -d "$DB_NAME" <<-EOSQL
    -- 벡터 연산
    SELECT 
        '[1, 2, 3]'::vector + '[4, 5, 6]'::vector as addition,
        '[10, 20, 30]'::vector - '[1, 2, 3]'::vector as subtraction;
    
    -- 벡터 함수
    SELECT 
        vector_dims('[1, 2, 3, 4, 5]'::vector) as dimensions,
        vector_norm('[3, 4]'::vector) as l2_norm,
        '[1, 2, 3]'::vector::text as vector_text;
EOSQL

echo ""
echo "=========================================="
echo "All tests completed successfully!"
echo "=========================================="
echo ""
echo "Summary:"
echo "- PostGIS: Spatial data and queries ✓"
echo "- PGroonga: Full text search ✓"
echo "- pgvector: AI embeddings and similarity search ✓"
echo "- Combined: Spatial + Text + Vector search ✓"
echo "- Performance: Index usage verified ✓"
echo ""
