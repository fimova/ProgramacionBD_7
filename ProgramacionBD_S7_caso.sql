CREATE OR REPLACE PACKAGE pkg_acreditacion IS

    --variables públicas
    vp_valor_multa NUMBER;
    vp_valor_descuento NUMBER;

    --función de descuento edad
    FUNCTION fn_dscto_3era_edad (p_edad NUMBER) RETURN NUMBER;

    --función nombre especialidad
    FUNCTION fn_especialidadmed (p_id_esp NUMBER) RETURN VARCHAR2;

    --procedimiento principal
    PROCEDURE sp_pago_moroso (p_anio NUMBER);
END pkg_acreditacion;
/
    
CREATE OR REPLACE PACKAGE BODY pkg_acreditacion IS 

FUNCTION fn_especialidadmed (p_id_esp NUMBER)
    RETURN VARCHAR2
IS 
    v_nombre_esp VARCHAR2(50);
BEGIN
    SELECT nombre
    INTO v_nombre_esp
    FROM especialidad
    WHERE esp_id=p_id_esp;
    
    RETURN v_nombre_esp;
    
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Otra especialidad';

END fn_especialidadmed;

FUNCTION fn_dscto_3era_edad (p_edad NUMBER)
    RETURN NUMBER
IS 
    v_descuento NUMBER := 0; --inicializacion por defecto (sin descuento)
BEGIN
    IF p_edad BETWEEN 70 AND 75 THEN
        v_descuento := 0.12;
    ELSIF p_edad BETWEEN 76 AND 85 THEN
        v_descuento := 0.15;
    ELSIF p_edad >= 86 THEN
        v_descuento := 0.18;
    END IF;
    
    RETURN v_descuento;

END fn_dscto_3era_edad;

PROCEDURE sp_pago_moroso(p_anio NUMBER)
IS
    --cursor
    CURSOR c_morosidad IS
    SELECT
        p.pac_run,
        p.dv_run,
        p.fecha_nacimiento,
        INITCAP(p.pnombre || ' ' || p.snombre || ' ' || p.apaterno || ' ' || p.amaterno)
            AS pac_nombre,
        a.ate_id,
        m.esp_id,
        pa.fecha_venc_pago,
        pa.fecha_pago,
        (pa.fecha_pago - pa.fecha_venc_pago) AS dias_morosidad,
        a.costo
        FROM atencion a
        JOIN paciente p ON a.pac_run=p.pac_run
        JOIN medico m ON a.med_run = m.med_run
        JOIN pago_atencion pa ON a.ate_id=pa.ate_id
        WHERE EXTRACT(YEAR FROM pa.fecha_pago) = p_anio
            AND pa.fecha_pago > pa.fecha_venc_pago
        ORDER BY pa.fecha_venc_pago ASC, pac_nombre ASC;
            
    --varray        
    TYPE t_varray_multas IS VARRAY(7) OF NUMBER;
    v_multas t_varray_multas := t_varray_multas();
        
    --otras variables
    v_edad NUMBER;
    v_multa_dia NUMBER;
    v_monto_multa NUMBER;
    v_observacion VARCHAR2(100);
    v_especialidad VARCHAR2(50);
        
BEGIN
    
    --truncamiento tabla pago_moroso
    EXECUTE IMMEDIATE 'TRUNCATE TABLE PAGO_MOROSO';
        
    --carga de varray
    v_multas := t_varray_multas (
        1200, --med general
        1300, --trauma
        1700, --neuro y pediatria
        1900, --oftalmologia
        1100, --geriatria
        2000, --ginecobstetra
        2300 --dermatologia
        );
    
    FOR r IN c_morosidad LOOP
        --calculo de edad
        v_edad := TRUNC(MONTHS_BETWEEN(SYSDATE, r.fecha_nacimiento)/12);
        
        --llamar 1 sola vez la funcion agregandola a la variable
        v_especialidad := fn_especialidadmed(r.esp_id);
        
        --determinar valor de multa según especialidad
        CASE v_especialidad
            WHEN 'Medicina General' THEN v_multa_dia := v_multas(1);
            WHEN 'Traumatologia' THEN v_multa_dia := v_multas(2);
            WHEN 'Neurologia' THEN v_multa_dia := v_multas(3);
            WHEN 'Pediatria' THEN v_multa_dia := v_multas(3);
            WHEN 'Oftalmologia' THEN v_multa_dia := v_multas(4);
            WHEN 'Geriatria' THEN v_multa_dia := v_multas(5);
            WHEN 'Ginecologia' THEN v_multa_dia := v_multas(6);
            WHEN 'Dermatologia' THEN v_multa_dia := v_multas(7);
            ELSE 
            v_multa_dia := 0;
        END CASE;
            
        --guardar en variable pública
        vp_valor_multa := v_multa_dia;
    
        --calcular multa total y guardar en variable pública
        v_monto_multa := r.dias_morosidad * v_multa_dia;
    
        --aplicar descuento de edad
        IF v_edad >= 70 THEN
            vp_valor_descuento := fn_dscto_3era_edad(v_edad);
            v_monto_multa := v_monto_multa - (v_monto_multa * vp_valor_descuento);
            v_observacion := 'Paciente tenía ' || v_edad || ' a la fecha de atención. Se aplicó descuento paciente mayor a 70 años';
        ELSE
            vp_valor_descuento := 0;
        END IF;
             
            
        --INSERT en tabla pago_moroso
        INSERT INTO pago_moroso
        VALUES (
            r.pac_run,
            r.dv_run,
            r.pac_nombre,
            r.ate_id,
            r.fecha_venc_pago,
            r.fecha_pago,
            r.dias_morosidad,
            v_especialidad,
            r.costo,
            v_monto_multa,
            v_observacion
            );
            
    END LOOP; 
END;

END pkg_acreditacion;
/

--PRUEBA
BEGIN
    pkg_acreditacion.sp_pago_moroso(EXTRACT(YEAR FROM SYSDATE)-1);
END;
/

SELECT * FROM PAGO_MOROSO;