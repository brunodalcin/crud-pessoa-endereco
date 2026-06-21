INSERT INTO pessoa (flnatureza, dsdocumento, nmprimeiro, nmsegundo, dtregistro)
VALUES
    (0, '12345678900', 'Bruno', 'Silva', CURRENT_DATE),
    (1, '11222333000199', 'Empresa', 'Teste', CURRENT_DATE - INTERVAL '5 days');

INSERT INTO endereco (idpessoa, dscep)
VALUES
    (1, '01001000'),
    (2, '20040002');

INSERT INTO endereco_integracao (idendereco, dsuf, nmcidade, nmbairro, nmlogradouro, dscomplemento)
VALUES
    (1, 'SP', 'Sao Paulo', 'Centro', 'Praca da Se', 'Seed local'),
    (2, 'RJ', 'Rio de Janeiro', 'Centro', 'Rua da Assembleia', 'Seed local');
