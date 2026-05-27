-- ============================================================
-- VMS - DDL (Structure)
-- Tables, contraintes, index, fonctions, triggers, vues
-- ============================================================

CREATE SEQUENCE public.audit_log_id_seq START WITH 1 INCREMENT BY 1 NO MINVALUE NO MAXVALUE CACHE 1;
CREATE SEQUENCE public.client_refclient_seq AS integer START WITH 1 INCREMENT BY 1 NO MINVALUE NO MAXVALUE CACHE 1;
CREATE SEQUENCE public.facture_num_seq AS integer START WITH 1 INCREMENT BY 1 NO MINVALUE NO MAXVALUE CACHE 1;

CREATE TABLE public.users (
    username character varying(100) NOT NULL,
    nom character varying(100) NOT NULL,
    prenom character varying(100) NOT NULL,
    email character varying(150) NOT NULL,
    userpassword character varying(255) NOT NULL,
    userrole character varying(50) NOT NULL,
    titre character varying(100),
    ddl date DEFAULT CURRENT_DATE,
    statususer character varying(20) DEFAULT 'Actif',
    CONSTRAINT users_statususer_check CHECK (statususer IN ('Actif','Inactif')),
    CONSTRAINT users_userrole_check CHECK (userrole IN ('SuperUser','Superviseur','Initiateur','Approbateur','Comptable'))
);

CREATE TABLE public.client (
    refclient integer DEFAULT nextval('public.client_refclient_seq') NOT NULL,
    nomclient character varying(150) NOT NULL,
    email character varying(150) NOT NULL,
    adresse character varying(255),
    tel integer
);

CREATE TABLE public.magasin (
    refmagasin character varying(50) NOT NULL,
    nommagasin character varying(150) NOT NULL,
    adresse character varying(255),
    ville character varying(100),
    tel character varying(20),
    email character varying(150),
    responsable character varying(150),
    statut character varying(20) DEFAULT 'Actif' NOT NULL,
    datecreation date DEFAULT CURRENT_DATE NOT NULL,
    CONSTRAINT magasin_statut_check CHECK (statut IN ('Actif','Inactif'))
);

CREATE TABLE public.demande (
    refdemande character varying(50) NOT NULL,
    datecreation date DEFAULT CURRENT_DATE,
    nbvouchers integer NOT NULL,
    valeurvoucher integer NOT NULL,
    statusdemande character varying(30) DEFAULT 'initié' NOT NULL,
    "Initiateur" character varying(150),
    payeur character varying(150),
    approbateur character varying(150),
    refclient character varying(20) NOT NULL,
    CONSTRAINT demande_nbvouchers_check CHECK (nbvouchers > 0),
    CONSTRAINT demande_valeurvoucher_check CHECK (valeurvoucher > 0),
    CONSTRAINT demande_statusdemande_check CHECK (statusdemande IN ('initié','approuvé','rejeté','annulé','payé'))
);

CREATE TABLE public.facture (
    refacture character varying(50) NOT NULL,
    refdemande character varying(50) NOT NULL,
    montanttotal numeric(12,2) NOT NULL,
    datecreation date DEFAULT CURRENT_DATE NOT NULL,
    dateecheance date,
    statutfacture character varying(30) DEFAULT 'En attente' NOT NULL,
    creeparusername character varying(100),
    notes text,
    CONSTRAINT facture_montant_check CHECK (montanttotal > 0),
    CONSTRAINT facture_statutfacture_check CHECK (statutfacture IN ('En attente','Payee','Annulee'))
);

CREATE TABLE public.voucher (
    refvoucher character varying(50) NOT NULL,
    refdemande character varying(50),
    valeur integer NOT NULL,
    datecreation date DEFAULT CURRENT_DATE,
    dateexpiration date,
    statut character varying(20) DEFAULT 'Actif' NOT NULL,
    refclient character varying(20),
    redeemedby character varying(100),
    redeemedon date,
    refmagasin character varying(50),
    CONSTRAINT voucher_valeur_check CHECK (valeur > 0),
    CONSTRAINT voucher_statut_check CHECK (statut IN ('Actif','Expiré','Utilisé','Annule'))
);

CREATE TABLE public.audit_log (
    id bigint DEFAULT nextval('public.audit_log_id_seq') NOT NULL,
    horodatage timestamp with time zone DEFAULT now() NOT NULL,
    utilisateur character varying(150),
    action character varying(50) NOT NULL,
    table_cible character varying(50),
    ref_cible character varying(100),
    ancienne_valeur text,
    nouvelle_valeur text,
    contexte text
);

ALTER TABLE ONLY public.users     ADD CONSTRAINT users_pkey      PRIMARY KEY (username);
ALTER TABLE ONLY public.users     ADD CONSTRAINT users_email_key  UNIQUE (email);
ALTER TABLE ONLY public.client    ADD CONSTRAINT client_pkey      PRIMARY KEY (refclient);
ALTER TABLE ONLY public.client    ADD CONSTRAINT client_email_key UNIQUE (email);
ALTER TABLE ONLY public.magasin   ADD CONSTRAINT magasin_pkey     PRIMARY KEY (refmagasin);
ALTER TABLE ONLY public.demande   ADD CONSTRAINT demande_pkey     PRIMARY KEY (refdemande);
ALTER TABLE ONLY public.facture   ADD CONSTRAINT facture_pkey     PRIMARY KEY (refacture);
ALTER TABLE ONLY public.voucher   ADD CONSTRAINT voucher_pkey     PRIMARY KEY (refvoucher);
ALTER TABLE ONLY public.audit_log ADD CONSTRAINT audit_log_pkey   PRIMARY KEY (id);

ALTER TABLE ONLY public.voucher ADD CONSTRAINT voucher_refdemande_fkey
    FOREIGN KEY (refdemande) REFERENCES public.demande(refdemande) ON DELETE CASCADE;
ALTER TABLE ONLY public.voucher ADD CONSTRAINT voucher_refmagasin_fkey
    FOREIGN KEY (refmagasin) REFERENCES public.magasin(refmagasin) ON DELETE SET NULL;
ALTER TABLE ONLY public.facture ADD CONSTRAINT facture_refdemande_fkey
    FOREIGN KEY (refdemande) REFERENCES public.demande(refdemande) ON DELETE CASCADE;

CREATE INDEX idx_client_email      ON public.client    USING btree (email);
CREATE INDEX idx_demande_statut    ON public.demande   USING btree (statusdemande);
CREATE INDEX idx_voucher_demande   ON public.voucher   USING btree (refdemande);
CREATE INDEX idx_voucher_statut    ON public.voucher   USING btree (statut);
CREATE INDEX idx_magasin_statut    ON public.magasin   USING btree (statut);
CREATE INDEX idx_facture_demande   ON public.facture   USING btree (refdemande);
CREATE INDEX idx_facture_statut    ON public.facture   USING btree (statutfacture);
CREATE INDEX idx_audit_horodatage  ON public.audit_log USING btree (horodatage DESC);
CREATE INDEX idx_audit_utilisateur ON public.audit_log USING btree (utilisateur);
CREATE INDEX idx_audit_table       ON public.audit_log USING btree (table_cible);
CREATE INDEX idx_audit_action      ON public.audit_log USING btree (action);

CREATE OR REPLACE FUNCTION public.fn_audit_demande() RETURNS trigger LANGUAGE plpgsql AS $func$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO public.audit_log (utilisateur,action,table_cible,ref_cible,nouvelle_valeur)
        VALUES (NEW."Initiateur",'CREATE','demande',NEW.refdemande,row_to_json(NEW)::text);
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        IF OLD.statusdemande IS DISTINCT FROM NEW.statusdemande THEN
            INSERT INTO public.audit_log (utilisateur,action,table_cible,ref_cible,ancienne_valeur,nouvelle_valeur)
            VALUES (NEW."Initiateur",'STATUS_CHANGE:'||OLD.statusdemande||'->'||NEW.statusdemande,
                'demande',NEW.refdemande,row_to_json(OLD)::text,row_to_json(NEW)::text);
        END IF;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO public.audit_log (utilisateur,action,table_cible,ref_cible,ancienne_valeur)
        VALUES (OLD."Initiateur",'DELETE','demande',OLD.refdemande,row_to_json(OLD)::text);
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$func$;

CREATE OR REPLACE FUNCTION public.fn_audit_voucher() RETURNS trigger LANGUAGE plpgsql AS $func$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO public.audit_log (utilisateur,action,table_cible,ref_cible,nouvelle_valeur)
        VALUES (NEW.redeemedby,'CREATE','voucher',NEW.refvoucher,row_to_json(NEW)::text);
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        IF OLD.statut IS DISTINCT FROM NEW.statut THEN
            INSERT INTO public.audit_log (utilisateur,action,table_cible,ref_cible,ancienne_valeur,nouvelle_valeur,contexte)
            VALUES (NEW.redeemedby,'STATUS_CHANGE:'||OLD.statut||'->'||NEW.statut,'voucher',NEW.refvoucher,
                row_to_json(OLD)::text,row_to_json(NEW)::text,
                CASE WHEN NEW.refmagasin IS NOT NULL THEN 'Magasin: '||NEW.refmagasin ELSE NULL END);
        END IF;
        RETURN NEW;
    END IF;
    RETURN NULL;
END;
$func$;

CREATE OR REPLACE PROCEDURE public.generer_vouchers(IN p_refdemande character varying, IN p_username character varying)
LANGUAGE plpgsql AS $proc$
DECLARE
    v_nbvouchers integer; v_valeur integer;
    v_refclient character varying(20); v_statut character varying(30);
    i integer; v_refvoucher character varying(50);
BEGIN
    SELECT nbvouchers,valeurvoucher,refclient,statusdemande
    INTO v_nbvouchers,v_valeur,v_refclient,v_statut
    FROM public.demande WHERE refdemande=p_refdemande;
    IF NOT FOUND THEN RAISE EXCEPTION 'Demande % introuvable.',p_refdemande; END IF;
    IF v_statut<>'approuvé' THEN RAISE EXCEPTION 'Demande % non approuvée.',p_refdemande; END IF;
    IF EXISTS(SELECT 1 FROM public.voucher WHERE refdemande=p_refdemande) THEN
        RAISE EXCEPTION 'Vouchers existent deja pour %.',p_refdemande;
    END IF;
    FOR i IN 1..v_nbvouchers LOOP
        v_refvoucher:='VOU-'||upper(lpad(to_hex((random()*4294967295)::bigint),8,'0'));
        WHILE EXISTS(SELECT 1 FROM public.voucher WHERE refvoucher=v_refvoucher) LOOP
            v_refvoucher:='VOU-'||upper(lpad(to_hex((random()*4294967295)::bigint),8,'0'));
        END LOOP;
        INSERT INTO public.voucher(refvoucher,refdemande,valeur,datecreation,dateexpiration,statut,refclient)
        VALUES(v_refvoucher,p_refdemande,v_valeur,CURRENT_DATE,CURRENT_DATE+INTERVAL '1 year','Actif',v_refclient);
    END LOOP;
    INSERT INTO public.audit_log(utilisateur,action,table_cible,ref_cible,nouvelle_valeur)
    VALUES(p_username,'GENERATE_VOUCHERS','demande',p_refdemande,
        json_build_object('nb_generes',v_nbvouchers,'valeur_unitaire',v_valeur,'refclient',v_refclient)::text);
END;
$proc$;

CREATE OR REPLACE PROCEDURE public.racheter_voucher(IN p_refvoucher character varying, IN p_refmagasin character varying, IN p_username character varying)
LANGUAGE plpgsql AS $proc$
DECLARE v_statut character varying(20); v_dateexp date;
BEGIN
    SELECT statut,dateexpiration INTO v_statut,v_dateexp
    FROM public.voucher WHERE refvoucher=p_refvoucher FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Voucher % introuvable.',p_refvoucher; END IF;
    IF v_statut<>'Actif' THEN RAISE EXCEPTION 'Voucher % non utilisable (statut: %).',p_refvoucher,v_statut; END IF;
    IF v_dateexp<CURRENT_DATE THEN
        UPDATE public.voucher SET statut='Expiré' WHERE refvoucher=p_refvoucher;
        RAISE EXCEPTION 'Voucher % expire.',p_refvoucher;
    END IF;
    UPDATE public.voucher SET statut='Utilisé',redeemedby=p_username,redeemedon=CURRENT_DATE,refmagasin=p_refmagasin
    WHERE refvoucher=p_refvoucher;
END;
$proc$;

CREATE TRIGGER trg_audit_demande AFTER INSERT OR UPDATE OR DELETE ON public.demande FOR EACH ROW EXECUTE FUNCTION public.fn_audit_demande();
CREATE TRIGGER trg_audit_voucher AFTER INSERT OR UPDATE ON public.voucher FOR EACH ROW EXECUTE FUNCTION public.fn_audit_voucher();

CREATE OR REPLACE VIEW public.v_demandes AS
SELECT d.refdemande, d.datecreation, d.nbvouchers, d.valeurvoucher,
       (d.nbvouchers * d.valeurvoucher) AS montanttotal,
       d.statusdemande, d."Initiateur", d.payeur, d.approbateur,
       c.nomclient, c.email AS emailclient
FROM public.demande d JOIN public.client c ON c.refclient::text = d.refclient;

CREATE OR REPLACE VIEW public.v_demandes_attente_paiement AS
SELECT * FROM public.v_demandes WHERE statusdemande = 'approuvé';

CREATE OR REPLACE VIEW public.v_vouchers_etat AS
SELECT v.refvoucher, v.refdemande, v.valeur, v.datecreation, v.dateexpiration,
       v.statut, v.redeemedby, v.redeemedon, v.refmagasin, m.nommagasin, c.nomclient
FROM public.voucher v
LEFT JOIN public.magasin m ON m.refmagasin = v.refmagasin
LEFT JOIN public.client  c ON c.refclient::text = v.refclient;

CREATE OR REPLACE VIEW public.v_vouchers_expiration_proche AS
SELECT * FROM public.v_vouchers_etat
WHERE statut = 'Actif'
  AND dateexpiration >= CURRENT_DATE
  AND dateexpiration <= CURRENT_DATE + INTERVAL '30 days';