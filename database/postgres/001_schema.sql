CREATE TABLE pessoa (
    idpessoa BIGSERIAL NOT NULL,
    flnatureza SMALLINT NOT NULL,
    dsdocumento VARCHAR(20) NOT NULL,
    nmprimeiro VARCHAR(100) NOT NULL,
    nmsegundo VARCHAR(100) NOT NULL,
    dtregistro DATE NULL,
    CONSTRAINT pessoa_pk PRIMARY KEY (idpessoa)
);

CREATE TABLE endereco (
    idendereco BIGSERIAL NOT NULL,
    idpessoa BIGINT NOT NULL,
    dscep VARCHAR(15) NULL,
    CONSTRAINT endereco_pk PRIMARY KEY (idendereco),
    CONSTRAINT endereco_fk_pessoa FOREIGN KEY (idpessoa)
        REFERENCES pessoa(idpessoa)
        ON DELETE CASCADE
);

CREATE INDEX endereco_idpessoa ON endereco (idpessoa);

CREATE TABLE endereco_integracao (
    idendereco BIGINT NOT NULL,
    dsuf VARCHAR(50) NULL,
    nmcidade VARCHAR(100) NULL,
    nmbairro VARCHAR(50) NULL,
    nmlogradouro VARCHAR(100) NULL,
    dscomplemento VARCHAR(100) NULL,
    CONSTRAINT enderecointegracao_pk PRIMARY KEY (idendereco),
    CONSTRAINT enderecointegracao_fk_endereco FOREIGN KEY (idendereco)
        REFERENCES endereco(idendereco)
        ON DELETE CASCADE
);
