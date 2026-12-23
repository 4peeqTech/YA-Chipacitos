/**
 * Cookie con lo que eligió la persona en este navegador (menú lateral angosto,
 * guardado como 'oculto', o completo, 'visible'): el layout la lee para dibujar el menú así de entrada. Va en un
 * módulo común porque una constante exportada desde un archivo 'use client'
 * llega al servidor como referencia de cliente, no como texto.
 */
export const COOKIE_MENU = 'menu_lateral'
